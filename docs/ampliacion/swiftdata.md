
**SwiftData** es el framework de persistencia que Apple presentó en iOS 17 (Xcode 15) como alternativa "moderna" a Core Data. Por debajo usa la misma maquinaria que Core Data (de hecho, el almacenamiento sigue siendo una base de datos SQLite gestionada por Core Data), pero la forma de trabajar desde Swift es mucho más sencilla: no hay editor visual, ni código generado, ni clases heredadas de Objective-C.

En estos apuntes vamos a ver el mismo modelo de mensajería que vimos en una sesión anterior del módulo, pero con SwiftData. Como ya conocéis Core Data, nos centraremos sobre todo en las **diferencias**.

!!! warning "Versión mínima"
    SwiftData necesita iOS 17 o superior. Las primeras versiones (iOS 17) tenían bastantes errores, sobre todo en el borrado de objetos relacionados, como veremos más adelante.

## El modelo

En SwiftData **el modelo de datos es código Swift**. No hay archivo `.xcdatamodeld`: cada entidad es una clase marcada con la macro `@Model`, y sus propiedades almacenadas son los atributos y relaciones. Este sería el modelo de mensajería:

```swift
import Foundation
import SwiftData

@Model
class Usuario {
    @Attribute(.unique) var login: String
    var creditos: Int = 0
    var fechaAlta: Date
    @Relationship(deleteRule: .deny, inverse: \Mensaje.usuario)
    var mensajes: [Mensaje] = []
    @Relationship(inverse: \Grupo.miembros)
    var grupos: [Grupo] = []

    init(login: String, fechaAlta: Date = .now) {
        self.login = login
        self.fechaAlta = fechaAlta
    }
}

@Model
class Grupo {
    var nombre: String
    var fechaCreacion: Date
    @Relationship(deleteRule: .cascade, inverse: \Mensaje.grupo)
    var mensajes: [Mensaje] = []
    var miembros: [Usuario] = []

    init(nombre: String, fechaCreacion: Date = .now) {
        self.nombre = nombre
        self.fechaCreacion = fechaCreacion
    }
}

@Model
class Mensaje {
    var texto: String
    var fecha: Date
    var usuario: Usuario?
    var grupo: Grupo?

    init(texto: String, fecha: Date = .now) {
        self.texto = texto
        self.fecha = fecha
    }
}
```

![](../modelos_de_datos/img/modelo_mensajeria.svg "Modelo de datos de la aplicación de mensajería")


Fíjate en las diferencias con Core Data:

- **No hay código generado** ni `Codegen`. La clase que escribimos es la que se usa, así que podemos añadirle métodos y propiedades calculadas directamente, sin extensiones ni `Category/Extension`.
- **Los opcionales son de verdad**. Un atributo no opcional (`login: String`) es no opcional tanto en Swift como en la base de datos. A cambio, como en cualquier clase de Swift, hay que darle valor en el `init` (o un valor por defecto, como `creditos`).
- **Las relaciones "a muchos" son arrays de Swift** (`[Mensaje]`), no `NSSet`. No hay *casts* ni métodos `addToXXX`: se usan `append`, `remove`, etc. como con cualquier array.
- **La inversa se declara solo en uno de los dos lados**, con el parámetro `inverse` de `@Relationship`. Si se declara en los dos, no compila. En el ejemplo, la relación muchos a muchos entre `Usuario.grupos` y `Grupo.miembros` está declarada solo en `Usuario`.
- **Las delete rules** se indican también en `@Relationship`: `.nullify` (por defecto), `.cascade`, `.deny` y `.noAction`, con el mismo significado que en Core Data.
- **No hay relaciones ordenadas**. El orden de los elementos del array no se conserva en la base de datos. Si el orden importa (como en los mensajes de un grupo), hay que ordenar por un atributo, en este caso la `fecha`.
- **No hay reglas de validación** en el modelo (valores mínimo y máximo, longitud, expresiones regulares...). Las comprobaciones las tenemos que hacer nosotros en el código antes de guardar.

Algunas otras posibilidades de `@Attribute` y de los tipos de los atributos:

- `@Attribute(.unique)`: restricción de valores únicos (veremos que funciona distinto que en Core Data).
- `@Attribute(.externalStorage)`: el equivalente a `Allows External Storage`, para datos binarios grandes (`Data`).
- `@Transient`: la propiedad no se guarda en la base de datos.
- Cualquier tipo `Codable` se puede guardar directamente como atributo. Por ejemplo, `var intereses: [String] = []` funciona sin más, sin necesidad de atributos `Transformable`.

## El contenedor y el contexto

Los conceptos son los mismos que en Core Data, con otros nombres:

- El **contenedor** es un `ModelContainer` (en Core Data, `NSPersistentContainer`).
- El **contexto** es un `ModelContext` (en Core Data, `NSManagedObjectContext`).

Ya no hace falta escribir un `PersistenceController`. Para crear el contenedor y ponerlo en el entorno basta con un modificador en el archivo de la app, indicando las clases del modelo:

```swift
import SwiftUI
import SwiftData

@main
struct MensajeriaApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [Usuario.self, Grupo.self, Mensaje.self])
    }
}
```

Y en las vistas obtenemos el contexto del entorno, de forma muy parecida a Core Data:

```swift
@Environment(\.modelContext) private var contexto
```

### Las *previews*

Para las *previews* necesitamos, como en Core Data, un contenedor en memoria. Si no necesitamos datos de ejemplo, basta con el mismo modificador con `inMemory: true`:

```swift
#Preview {
    NuevoUsuarioView()
        .modelContainer(for: [Usuario.self, Grupo.self, Mensaje.self], inMemory: true)
}
```

Si queremos datos de ejemplo, creamos el contenedor nosotros, insertamos los datos en su contexto principal (`mainContext`) y se lo pasamos a la vista:

```swift
#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let contenedor = try! ModelContainer(for: Usuario.self, Grupo.self, Mensaje.self,
                                         configurations: config)
    for login in ["pepe", "ana", "luis"] {
        contenedor.mainContext.insert(Usuario(login: login))
    }
    return ListaUsuariosView()
        .modelContainer(contenedor)
}
```

## CRUD

### Creación

La diferencia más importante con Core Data es que **los objetos se crean con su inicializador normal, sin contexto**, y después se insertan en el contexto con `insert`:

```swift
let pepe = Usuario(login: "pepe")
contexto.insert(pepe)
```

Mientras no lo insertemos, el objeto es un objeto Swift normal y corriente que el contexto desconoce.

### Relaciones

Las relaciones "a uno" se asignan como cualquier propiedad y las "a muchos" se manejan como arrays. **Como en Core Data, las inversas se actualizan automáticamente**:

```swift
let g = Grupo(nombre: "Quedada del viernes")
contexto.insert(g)
//pepe se une al grupo
g.miembros.append(pepe)
//ahora pepe.grupos contiene a g

let m = Mensaje(texto: "hola a todos")
contexto.insert(m)
m.usuario = pepe
m.grupo = g
//ahora m está en pepe.mensajes y en g.mensajes
```

> Es recomendable insertar los objetos en el contexto **antes** de establecer relaciones entre ellos, sobre todo en iOS 17.

### Guardado

El contexto principal tiene activado el **autoguardado**: SwiftData guarda los cambios pendientes automáticamente cada cierto tiempo y en ciertos eventos de la interfaz, así que muchas veces no hace falta llamar a `save`. De todos modos, podemos guardar explícitamente cuando queramos asegurarnos de que los cambios se han hecho persistentes:

```swift
try contexto.save()
```

Igual que en Core Data, tenemos `contexto.hasChanges` para saber si hay cambios pendientes y `contexto.rollback()` para descartarlos.

### Actualización

Basta con modificar las propiedades del objeto. Se guardarán con el siguiente autoguardado o al llamar a `save`:

```swift
pepe.creditos = 100
```

### Borrado

Igual que en Core Data, con el método `delete` del contexto, y se aplican las *delete rules*:

```swift
contexto.delete(g)
```

!!! warning "Delete rules en SwiftData"
    En varias versiones de iOS ha habido errores con las *delete rules*: casos en los que `.cascade` no borra los objetos relacionados (por ejemplo, cuando se guarda explícitamente el contexto) o en los que `.deny` no tiene ningún efecto. Si tu aplicación depende de ellas, comprueba que funcionan como esperas en la versión de iOS que uses.

## Consultas

### En el código

El equivalente a `NSFetchRequest` es `FetchDescriptor`. Las condiciones se escriben con la macro `#Predicate`, **con sintaxis de Swift** en lugar de la sintaxis de cadenas de `NSPredicate`, y la ordenación con `SortDescriptor`:

```swift
//todos los usuarios, ordenados por login
let todos = FetchDescriptor<Usuario>(sortBy: [SortDescriptor(\.login)])
let usuarios = try contexto.fetch(todos)

//los usuarios con créditos
let conCreditos = FetchDescriptor<Usuario>(predicate: #Predicate { $0.creditos > 0 })
let cuantos = try contexto.fetchCount(conCreditos)
```

Una ventaja de `#Predicate` es que el compilador comprueba la condición: si nos equivocamos en el nombre de una propiedad o en su tipo, el código no compila (con `NSPredicate` el error aparecía al ejecutar).

### En las vistas

El equivalente a `@FetchRequest` es `@Query`, que igualmente **actualiza la vista automáticamente** cuando cambian los datos. La diferencia es que el resultado es directamente un array de Swift:

```swift
struct ListaUsuariosView: View {
    @Query(sort: \Usuario.login) private var usuarios: [Usuario]

    var body: some View {
        List(usuarios) { usuario in
            Text(usuario.login)
        }
    }
}
```

Fíjate en que no necesitamos `?? ""`: `login` no es opcional.

## Restricciones de valores únicos: *upsert*

En Core Data, si guardamos un usuario con un `login` repetido, con la *merge policy* por defecto `save` lanza un error. **En SwiftData no hay error**: si insertamos un objeto cuyo atributo único coincide con el de otro ya existente, SwiftData **actualiza el objeto existente** con los valores del nuevo. Es lo que se llama un *upsert* (*update* + *insert*), y es el equivalente a la *merge policy* `mergeByPropertyObjectTrump` de Core Data.

```swift
let pepe1 = Usuario(login: "pepe")
pepe1.creditos = 10
contexto.insert(pepe1)
try contexto.save()

let pepe2 = Usuario(login: "pepe")
pepe2.creditos = 50
contexto.insert(pepe2)
try contexto.save()   //no da error
//en la base de datos hay UN solo pepe, con 50 créditos
```

> Este es el comportamiento que Apple describe como intencionado, pero en algunas versiones de iOS ha habido errores (en lugar del *upsert*, *crashes* al guardar o duplicados). Como con las *delete rules*, conviene comprobarlo en la versión que uséis.

Esto es útil, por ejemplo, para sincronizar datos descargados de un servidor, pero en el ejemplo de la mensajería no es lo que queremos: si alguien intenta registrarse con un `login` que ya existe, **le estaríamos "quitando" la cuenta al usuario anterior**. Para evitarlo hay que comprobar antes, con una consulta, si el `login` ya está ocupado.

## SwiftData y SwiftUI

SwiftData está pensado para usarse con SwiftUI, y eso se nota en varios detalles que cambian la forma de escribir la interfaz respecto a Core Data.

### Los objetos son observables

Las clases `@Model` son automáticamente *observables* (usan el framework *Observation* de iOS 17). Si pasamos un objeto a una subvista como una propiedad normal, la vista se redibujará sola cuando cambien las propiedades del objeto que usa:

```swift
struct FilaUsuarioView: View {
    let usuario: Usuario

    var body: some View {
        //si cambian los créditos, la fila se actualiza sola
        Text("\(usuario.login): \(usuario.creditos) créditos")
    }
}
```

En Core Data los objetos también son observables (`NSManagedObject` es un `ObservableObject`), pero para que la subvista se entere de los cambios hay que declarar la propiedad como `@ObservedObject var usuario: Usuario`. Si se nos olvida, la vista no se actualiza.

### Edición directa con `@Bindable`

Para que un control de la interfaz modifique directamente una propiedad del objeto, declaramos el objeto con `@Bindable` y usamos `$`, como con las variables `@State`:

```swift
struct EditarUsuarioView: View {
    @Bindable var usuario: Usuario

    var body: some View {
        Form {
            TextField("Login", text: $usuario.login)
            Stepper("Créditos: \(usuario.creditos)", value: $usuario.creditos)
        }
    }
}
```

Lo que escribe el usuario va directamente al objeto, y con el autoguardado se acaba guardando en la base de datos sin tener que llamar a `save`.

En Core Data esto es más incómodo: como los atributos son opcionales de Swift, `$usuario.login` es de tipo `Binding<String?>`, y `TextField` necesita un `Binding<String>`. Por eso en la sesión anterior usábamos variables `@State` intermedias para el texto de la nota, y luego copiábamos el valor al objeto al guardar.

> Ojo: si la edición es directa, no hay un "Cancelar" implícito. Si queremos que el usuario pueda descartar los cambios, hay que pensarlo explícitamente (por ejemplo, con `rollback()` o editando una copia de los valores).

### `@Query` no se puede modificar desde la vista

Con `@FetchRequest` de Core Data podemos cambiar la condición o el orden de la consulta en tiempo de ejecución, desde la propia vista, por ejemplo según lo que escribe el usuario en un buscador (`usuarios.nsPredicate = ...`). Con `@Query` no se puede.

La solución habitual es poner la lista en una subvista que recibe el filtro como parámetro y construye la consulta en su `init`:

```swift
struct ListaUsuariosView: View {
    @Query private var usuarios: [Usuario]

    init(buscando texto: String) {
        _usuarios = Query(filter: #Predicate { $0.login.contains(texto) },
                          sort: \Usuario.login)
    }

    var body: some View {
        List(usuarios) { usuario in
            Text(usuario.login)
        }
    }
}
```

`_usuarios` es la forma de acceder al *property wrapper* en sí, y no a su valor. La vista "padre" tendría el texto del buscador en una variable `@State` y crearía `ListaUsuariosView(buscando: texto)`. Cada vez que cambia el texto, SwiftUI vuelve a crear la subvista, y con ella la consulta.

## Tabla de equivalencias

| Core Data | SwiftData |
|---|---|
| Archivo `.xcdatamodeld` y editor visual | Clases con `@Model` |
| Clase generada (`Codegen`), hereda de `NSManagedObject` | La propia clase |
| `NSPersistentContainer` (`PersistenceController`) | `ModelContainer` (modificador `.modelContainer`) |
| `NSManagedObjectContext` | `ModelContext` |
| `@Environment(\.managedObjectContext)` | `@Environment(\.modelContext)` |
| `Usuario(context: contexto)` | `Usuario(...)` + `contexto.insert(u)` |
| Relaciones `NSSet` / `NSOrderedSet` | Arrays de Swift (sin orden garantizado) |
| `addToMiembros(u)` | `miembros.append(u)` |
| Inversa en los dos lados (en el editor) | `inverse:` en uno solo de los lados |
| Reglas de validación en el modelo | No hay: validar en el código |
| `save()` explícito | Autoguardado (y `save()` si queremos) |
| `NSFetchRequest` + `NSPredicate` | `FetchDescriptor` + `#Predicate` |
| `@FetchRequest` | `@Query` |
| Cambiar `nsPredicate`/`sortDescriptors` desde la vista | Crear la `@Query` en el `init` de una subvista |
| `@ObservedObject` en subvistas | Propiedad normal (los objetos son observables) |
| Bindings a atributos opcionales: incómodos | `@Bindable` y `$objeto.propiedad` |
| Restricción única: error al guardar (por defecto) | Restricción única: *upsert*, sin error |
| `Binary Data` + `Allows External Storage` | `Data` + `@Attribute(.externalStorage)` |
| Atributos `Transformable` | Cualquier tipo `Codable` |

## ¿Core Data o SwiftData?

SwiftData es claramente más cómodo de usar desde Swift y SwiftUI, y es la dirección en la que va Apple. Pero Core Data sigue siendo útil conocerlo:

- Muchísimas aplicaciones existentes usan Core Data, y lo seguiréis encontrando en proyectos reales.
- SwiftData funciona sobre Core Data, así que entender Core Data (contexto, grafo de objetos, inversas, *delete rules*...) ayuda a entender lo que pasa "por debajo" en SwiftData.
- Core Data es más maduro: tiene funcionalidades que SwiftData no tiene (relaciones ordenadas, reglas de validación, *merge policies* configurables...) y menos errores.
- SwiftData necesita iOS 17 como mínimo.
