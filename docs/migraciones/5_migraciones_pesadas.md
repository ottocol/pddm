# 6.5 Migraciones pesadas

Hay muchos cambios que Core Data no puede deducir automáticamente. Por ejemplo, si queremos dividir un atributo en dos, calcular el valor de un atributo nuevo a partir de otros, o convertir un atributo en una entidad. En estos casos tenemos que especificar nosotros cómo transformar los datos del modelo antiguo al nuevo.

## El ejemplo

Supongamos que en una versión de nuestra app de mensajería quisimos que los usuarios pudieran clasificar sus grupos por categorías ("Familia", "Trabajo", "Amigos"...), como las listas de chats de WhatsApp, y lo resolvimos de la forma más rápida: añadiendo a `Grupo` un atributo `categoria` de tipo `String` (una migración ligera, ya que es un atributo nuevo). Con el tiempo nos hemos dado cuenta de que no es buena idea: el nombre de cada categoría se repite en todos sus grupos, si alguien lo escribe de forma ligeramente distinta ("Trabajo" y "trabajo") tendremos dos categorías diferentes, y no podemos guardar más información sobre las categorías, por ejemplo un color o un icono para mostrarlas en la lista. Sería mejor tener una entidad `Categoria` aparte, con un atributo `nombre`, y una relación "uno a muchos" entre `Categoria` y `Grupo`.

Así, en la nueva versión del modelo:

- Creamos la entidad `Categoria`, con un atributo `nombre` de tipo `String`.
- Eliminamos el atributo `categoria` de `Grupo`, y en su lugar creamos una relación `categoria` "a uno" de `Grupo` a `Categoria`, con su inversa `grupos` "a muchos".

Core Data no tiene forma de saber que hay que crear una `Categoria` por cada nombre distinto que aparezca en los grupos, y asociarle los grupos correspondientes. Esto lo tendremos que hacer nosotros.

## Cómo funciona una migración manual

En una migración manual Core Data abre la base de datos antigua, crea una nueva vacía con el nuevo modelo, y va recorriendo los objetos antiguos creando a partir de ellos los objetos nuevos. Las reglas para crear los objetos nuevos a partir de los antiguos se definen en un ***mapping model***. Para los casos que no se puedan expresar en el *mapping model*, escribiremos código en una clase llamada ***migration policy***.

A diferencia de las ligeras, estas migraciones cargan los objetos en memoria, por lo que son mucho más lentas y consumen más recursos. Con muchos datos, la app debería mostrar al usuario algún indicador de que se está realizando la operación.

## 1. Crear la nueva versión del modelo

Como siempre, guardamos un punto de restauración, creamos una nueva versión del modelo, hacemos en ella los cambios y la marcamos como versión actual.

## 2. Crear el *mapping model*

En `File > New > File...` seleccionamos la plantilla `Mapping Model` (en la sección `Core Data`). El asistente nos preguntará cuál es la versión de origen del modelo, cuál la de destino, y el nombre del nuevo archivo `.xcmappingmodel`.

Si abrimos el archivo creado, veremos que Xcode ha intentado deducir la correspondencia entre las dos versiones.

![](img/mapping_model.png)

A la izquierda están los ***entity mappings***, que indican cómo crear los objetos de cada entidad nueva a partir de los de la antigua. Normalmente se llaman con el nombre de la entidad antigua y la nueva, por ejemplo `GrupoToGrupo`. Para cada uno, a la derecha vemos los ***attribute mappings*** y los ***relationship mappings***, con una expresión que indica de dónde sacar el valor de cada atributo o relación. Por ejemplo, `$source.nombre` indica que el valor del atributo `nombre` del nuevo grupo se copiará del atributo `nombre` del grupo origen (`$source`).

Normalmente Xcode deduce bien la mayoría de correspondencias, pero **hay que revisarlas**. En nuestro ejemplo, en el *entity mapping* `GrupoToGrupo`, la relación `categoria` debe quedar **sin expresión** (*Value Expression* vacía), ya que la estableceremos por código.

> El *mapping model* está ligado a las dos versiones concretas del modelo que elegimos al crearlo. **Si después modificamos la versión de destino, el *mapping model* deja de ser válido** y Core Data no lo encontrará al migrar. En ese caso hay que volver a seleccionar la versión de destino en el inspector del *mapping model*, o crearlo de nuevo.

## 3. Crear la *migration policy*

La creación de los objetos nuevos a partir de los antiguos la hace la clase `NSEntityMigrationPolicy`. Para personalizarla, creamos una clase que herede de ella y sobreescribimos el método `createDestinationInstances(forSource:in:manager:)`, que se llama una vez por cada objeto antiguo de la entidad.

La forma más sencilla de hacerlo es llamar primero a la implementación de `super`, que crea el objeto nuevo y le copia los atributos según el *mapping model*, y después completarlo con lo que haga falta:

```swift
import CoreData

class CategoriasMigrationPolicy: NSEntityMigrationPolicy {
    //Categorías ya creadas, por nombre, para no crear dos con el mismo nombre
    private var categorias: [String: NSManagedObject] = [:]

    override func createDestinationInstances(forSource sInstance: NSManagedObject,
                                             in mapping: NSEntityMapping,
                                             manager: NSMigrationManager) throws {
        //1. Core Data crea el grupo nuevo y copia los atributos según el mapping model
        try super.createDestinationInstances(forSource: sInstance, in: mapping, manager: manager)

        //2. Obtenemos el grupo nuevo que se acaba de crear
        guard let grupoDestino = manager.destinationInstances(forEntityMappingName: mapping.name,
                                                              sourceInstances: [sInstance]).first
        else { return }

        //3. Leemos el antiguo atributo "categoria" del grupo origen
        guard let nombreCategoria = sInstance.value(forKey: "categoria") as? String,
              !nombreCategoria.isEmpty
        else { return }

        //4. Buscamos la categoría entre las ya creadas, o la creamos si es la primera
        let categoria: NSManagedObject
        if let existente = categorias[nombreCategoria] {
            categoria = existente
        } else {
            categoria = NSEntityDescription.insertNewObject(forEntityName: "Categoria",
                                                            into: manager.destinationContext)
            categoria.setValue(nombreCategoria, forKey: "nombre")
            categorias[nombreCategoria] = categoria
        }

        //5. Asociamos el grupo nuevo con su categoría
        grupoDestino.setValue(categoria, forKey: "categoria")
    }
}
```

!!! warning "Durante la migración no se usan las clases de las entidades"
    Fíjate en que no usamos la clase `Grupo`, sino `NSManagedObject` y los métodos `value(forKey:)` y `setValue(_:forKey:)`. La clase `Grupo` que genera Xcode corresponde a la versión **actual** del modelo, en la que ya no existe el atributo `categoria` como `String`, así que no nos serviría para leer los datos antiguos. Durante una migración, los objetos de origen siguen la versión antigua del modelo y los de destino la nueva, y la única forma segura de acceder a sus propiedades es por su nombre.

Una vez creada la clase, hay que indicar en el *mapping model* que el *entity mapping* `GrupoToGrupo` debe usarla. Lo seleccionamos y en el panel de la derecha escribimos el nombre de la clase en el campo `Custom Policy`, **precedido del nombre del módulo**, que normalmente es el nombre del proyecto: `Mensajeria.CategoriasMigrationPolicy`.

![](img/mapping_model_custom_policy.png)

> Si olvidamos el nombre del módulo, Core Data no encontrará la clase y la migración fallará. Si el nombre del proyecto tiene espacios o guiones, en el nombre del módulo se sustituyen por guiones bajos.

## 4. Ejecutar la migración

Y ya está: no hay que cambiar el código del `PersistenceController`. Al arrancar, Core Data detectará que la base de datos se creó con una versión anterior del modelo, buscará en la app un *mapping model* para pasar de esa versión a la actual y, si lo encuentra, lo usará. Solo si no encuentra ninguno intentará hacer una migración ligera.

> Si queremos asegurarnos de que se usa nuestro *mapping model* y no una migración ligera (por ejemplo, porque hemos modificado el modelo de destino y el *mapping model* ha dejado de ser válido sin que nos demos cuenta), podemos desactivar temporalmente la inferencia automática en el inicializador del `PersistenceController`, antes de `loadPersistentStores`:
>
> ```swift
> container.persistentStoreDescriptions.first?.shouldInferMappingModelAutomatically = false
> ```
>
> Así, si Core Data no encuentra el *mapping model*, `loadPersistentStores` dará un error en lugar de intentar una migración ligera.

Gracias al punto de restauración, podemos ejecutar la migración, comprobar el resultado, corregir lo que haga falta y repetirla tantas veces como necesitemos.

## Saltos de versión

Core Data no encadena migraciones automáticamente. Si un usuario tiene instalada la versión 1 de nuestra app y se salta la 2, al instalar la 3 Core Data necesitará migrar directamente de la versión 1 del modelo a la 3. Si existe un *mapping model* de la 1 a la 2 y otro de la 2 a la 3, no los aplicará uno detrás de otro: necesitaremos un *mapping model* de la 1 a la 3, o bien escribir nosotros el código que haga las migraciones paso a paso. Es algo a tener en cuenta en una app publicada que tenga varias versiones del modelo.
La alternativa del apartado siguiente evita este problema.

## Alternativa: migración ligera + código propio

El *mapping model* y la *migration policy* funcionan, pero son poco flexibles: hay que trabajar con `NSManagedObject` y `value(forKey:)`, el *mapping model* deja de valer en cuanto tocamos la versión de destino, no se encadenan, y mientras se ejecutan la app no arranca. En la práctica, muchas veces es más sencillo **hacer una migración ligera que conserve los datos antiguos, y transformarlos después con nuestro propio código**.

### 1. La nueva versión del modelo

En lugar de eliminar el atributo `categoria` de `Grupo`, lo conservamos con otro nombre para no perder los datos:

- Creamos la entidad `Categoria`, con un atributo `nombre` de tipo `String`, igual que antes.
- En `Grupo`, cambiamos el nombre del atributo `categoria` a `categoriaAntigua`, poniendo `categoria` en su `Renaming ID` para que la migración ligera conserve los valores.
- Creamos la relación `categoria` "a uno" de `Grupo` a `Categoria`, con su inversa `grupos` "a muchos".

Todos estos cambios los puede deducir Core Data, así que la migración es ligera: se hace con SQL sobre el propio archivo, es rápida y no necesita *mapping model*. Después de ella, cada grupo tiene el nombre de su categoría en `categoriaAntigua` y la relación `categoria` vacía.

### 2. El código que crea las categorías

Ahora escribimos una función normal que, para cada grupo que aún tenga `categoriaAntigua`, busca o crea la `Categoria` correspondiente, se la asigna y borra el texto antiguo:

```swift
extension PersistenceController {
    /// Convierte el antiguo texto de categoría de cada grupo en un objeto Categoria.
    /// Se puede llamar en cada arranque: si no queda nada por convertir, no hace nada.
    func convertirCategorias() async throws {
        let contextoBg = container.newBackgroundContext()
        try await contextoBg.perform {
            let peticion = NSFetchRequest<Grupo>(entityName: "Grupo")
            peticion.predicate = NSPredicate(format: "categoriaAntigua != nil")
            let grupos = try contextoBg.fetch(peticion)
            guard !grupos.isEmpty else { return }

            //Categorías que ya existen, indexadas por su nombre en minúsculas
            var categorias: [String: Categoria] = [:]
            for categoria in try contextoBg.fetch(NSFetchRequest<Categoria>(entityName: "Categoria")) {
                categorias[(categoria.nombre ?? "").lowercased()] = categoria
            }

            for grupo in grupos {
                let nombre = (grupo.categoriaAntigua ?? "").trimmingCharacters(in: .whitespaces)
                if !nombre.isEmpty {
                    //"Trabajo" y "trabajo" acaban en la misma categoría
                    let clave = nombre.lowercased()
                    if let existente = categorias[clave] {
                        grupo.categoria = existente
                    } else {
                        let nueva = Categoria(context: contextoBg)
                        nueva.nombre = nombre
                        categorias[clave] = nueva
                        grupo.categoria = nueva
                    }
                }
                grupo.categoriaAntigua = nil
            }
            try contextoBg.save()
        }
    }
}
```

La llamamos al arrancar la app, por ejemplo desde la vista principal:

```swift
.task {
    try? await PersistenceController.shared.convertirCategorias()
}
```

Como la función trabaja en un contexto en segundo plano, la interfaz no se bloquea, y con `automaticallyMergesChangesFromParent` activado en el `viewContext` las vistas se actualizan solas al guardar. Si hubiera muchos objetos que convertir, podríamos procesarlos por lotes, como vimos en la sesión de concurrencia.

### Ventajas e inconvenientes

Comparado con el *mapping model*, esta forma de hacerlo tiene varias ventajas:

- **Es código Swift normal**: podemos usar las clases `Grupo` y `Categoria`, porque los datos ya están en la versión actual del modelo, y depurarlo como cualquier otro código.
- **Es más flexible**: en el ejemplo aprovechamos para unificar categorías escritas con mayúsculas distintas, algo complicado de expresar en un *mapping model*.
- **La app arranca enseguida**: la migración ligera es rápida y la conversión se hace en segundo plano.
- **Funciona aunque el usuario se salte versiones**: la migración ligera va directamente de la versión que tenga a la actual, y la función solo busca grupos con `categoriaAntigua`, venga de donde venga el almacén. Y si se interrumpe a medias, la siguiente vez continúa donde lo dejó.

A cambio, hay que tener en cuenta dos cosas:

- Durante unos instantes tras la migración, los grupos todavía no tienen su `categoria`, así que la interfaz debe funcionar aunque esté vacía.
- El atributo `categoriaAntigua` se queda en el modelo. No conviene eliminarlo en la siguiente versión de la app, porque un usuario que se la hubiera saltado perdería su categoría. Lo normal es mantenerlo bastante tiempo y quitarlo cuando estemos seguros de que ya nadie tiene la versión antigua.
