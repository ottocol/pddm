
# 7. Miniproyecto: *app* restaurante (2.5 puntos en total)

El objetivo es desarrollar una pequeña aplicación para gestionar pedidos *online* a un restaurante. La carta del restaurante se descarga de un servidor y se guarda en Core Data, junto con los pedidos que va haciendo el usuario. Usaremos buena parte de lo que hemos visto en el bloque: modelo de datos, restricciones de unicidad, consultas con secciones y búsqueda, relaciones, concurrencia...

Descárgate la plantilla de la aplicación desde Moodle. En ella está ya implementada la interfaz de usuario: tú tienes que implementar las funcionalidades relacionadas con Core Data. La plantilla compila y se puede ejecutar desde el principio: verás las tres pestañas de la app (la carta, el pedido actual y el historial de pedidos) con datos de ejemplo, que irás sustituyendo por los datos reales.

Estos son los archivos de la plantilla:

| Archivo | Contenido |
|---|---|
| `RestauranteApp.swift` | Estructura principal. Al arrancar llama a la actualización de la carta |
| `ContentView.swift` | El `TabView` con las tres pestañas |
| `Modelo/Plato+Extras.swift`, `Modelo/Pedido+Extras.swift` y `Modelo/LineaPedido+Extras.swift` | Extensiones de las entidades, con la lógica de la app. Su contenido está comentado hasta que crees el modelo de datos |
| `Persistencia/Persistence.swift` | El `PersistenceController`, como en la plantilla de Xcode |
| `Persistencia/NSManagedObjectContext+Guardar.swift` | Un método `guardar()` para guardar el contexto (ya está hecho) |
| `Persistencia/ActualizadorCarta.swift` | Descarga la carta del servidor y la guarda en Core Data |
| `Carta/CartaView.swift` y `Carta/FilaPlato.swift` | La carta y cada una de sus filas |
| `Pedido/PedidoActualView.swift` | La pestaña del pedido actual |
| `Pedido/FormularioPedido.swift` y `Pedido/FilaLinea.swift` | El formulario con las líneas del pedido, el total y los datos de entrega, y cada una de sus líneas |
| `Historial/HistorialView.swift` | El historial de pedidos |

En el código encontrarás comentarios `//TODO:` donde tienes que añadir código.

## Cómo está organizado el código

En una *app* con Core Data es fácil acabar con consultas, predicados y lógica repartidos por todas las vistas, y con el mismo cálculo escrito en tres sitios. En la plantilla seguimos este reparto:

- **Las vistas** (`Carta`, `Pedido`, `Historial`) muestran datos y responden a lo que hace el usuario. Declaran sus `@FetchRequest`, para que se actualicen solas, pero no construyen las consultas ni deciden las reglas del restaurante: llaman a lo que hay en el modelo.
- **Las extensiones de las entidades** (`Modelo`) contienen todo lo que "sabe" cómo funciona el restaurante: cuál es el pedido actual, cómo se añade un plato, cuánto suma un pedido... y también las consultas que usan las vistas, escritas una sola vez.
- **`Persistencia`** contiene la pila de Core Data y el trabajo que no tiene que ver con la interfaz, como descargar la carta.
- **Las filas** (`FilaPlato` y `FilaLinea`) ya están hechas. No reciben objetos de Core Data sino datos simples (nombre, precio, cantidad...) y una clausura con la acción a ejecutar al pulsar el botón "Añadir" o al cambiar la cantidad. Así no dependen del modelo y se pueden previsualizar sin base de datos.

Una convención importante: **los métodos de las extensiones modifican los objetos, pero no guardan**. Guarda quien los llama, con `contexto.guardar()`. Así, una acción que hace varios cambios se guarda de una vez, y no hay `save()` repartidos por todo el código.

!!! info "¿Y los *view models*?"
    Si vienes de otras arquitecturas, quizá esperabas un *view model* por pantalla. Con Core Data en SwiftUI, `@FetchRequest` solo funciona dentro de una vista: si moviéramos las consultas a un *view model*, perderíamos la actualización automática y tendríamos que reprogramarla a mano. Por eso aquí la lógica va al modelo, y las vistas se quedan con las consultas.

!!! warning "Si cambias el modelo de datos, borra la app"
    Si cambias el modelo después de haber ejecutado la app, al arrancar fallará con un error del tipo *"The model used to open the store is incompatible with the one used to create the store"*. En una app publicada haríamos una migración, pero aquí lo más rápido es borrar la app del simulador (mantener pulsado el icono > `Eliminar app`) y volver a ejecutarla.

## El modelo de datos (0.5 puntos)

**En el proyecto abre el fichero `Restaurante.xcdatamodeld` y crea el siguiente modelo de datos**

Nuestro modelo de datos debe tener tres entidades, `Plato`, `Pedido` y `LineaPedido`. Esta última es la que relaciona los platos con los pedidos, guardando cuántas unidades de un plato se han incluido en un pedido y a qué precio.

> En la figura, las flechas dobles representan relaciones "a muchos" y las flechas simples "a uno"

![](modelo_datos.png)

!!! info "Consejos"
    - Crea primero todas las entidades y después las relaciones, si no no podrás especificar la entidad destino de cada relación
    - Las relaciones por defecto se crean "a uno", recuerda modificar esto en el panel derecho de Xcode si es necesario
    - Deja el *Codegen* de las entidades como está (`Class Definition`)

Cada entidad debe tener las siguientes propiedades y relaciones

- `Plato`:
    + Propiedades:
        * `codigo` de tipo `Integer 32`. Es el identificador del plato en el servidor
        * `nombre` de tipo `String`
        * `descripcion` de tipo `String`
        * `precio` de tipo `Double`
        * `tipo` de tipo `String`
        * `disponible` de tipo `Boolean`, con valor por defecto "sí": en el panel derecho de Xcode, en el desplegable `Default Value`, elige `YES` (en el editor del modelo los booleanos aparecen como `YES`/`NO`, por herencia de Objective-C; en el código Swift son `true`/`false` como siempre)
    + Relaciones:
        * `lineasPedido`, relación "a muchos" con destino `LineaPedido`. La inversa es la relación `plato`. Como regla de borrado (*delete rule*) pon `Deny` (ver más abajo)
    + Restricciones: `codigo` debe ser único. Igual que con el nombre de las libretas en la app de notas, añádelo en el apartado `Constraints` del panel derecho al seleccionar la entidad
- `Pedido`:
    + Propiedades:
        *  `direccion` de tipo `String`
        *  `fecha` de tipo `Date`
        *  `telefono` de tipo `String`
    +  Relaciones:
        *  `lineasPedido`, relación "a muchos" con destino `LineaPedido`. La inversa es la relación `pedido`. En la regla de borrado pon `Cascade` para que al eliminar un pedido se eliminen automáticamente sus líneas.
-  `LineaPedido`:
    +  Propiedades
        *  `cantidad` de tipo `Integer 16`
        *  `precio` de tipo `Double`. Es el precio del plato **en el momento de pedirlo**
    +  Relaciones
        *  `pedido`, relación "a uno" con destino `Pedido`. La inversa es la relación `lineasPedido`
        *  `plato`, relación "a uno" con destino `Plato`. La inversa es la relación `lineasPedido`

**Deja todos los atributos como opcionales**. En particular, la fecha de un pedido tiene que poder ser `nil`, ya que la usaremos para distinguir el pedido que el usuario está haciendo en este momento (todavía sin fecha) de los ya realizados (ver el apartado del pedido actual).

Dos de estas decisiones tienen que ver con que la carta **cambia con el tiempo**: el restaurante sube precios, añade platos y retira otros. Pero los pedidos ya realizados son un registro de lo que pasó, y no deberían cambiar.

- **Los platos nunca se borran**: cuando el restaurante retira un plato de la carta, lo marcamos como no disponible. Así, las líneas de los pedidos antiguos siguen apuntando a él y el historial puede mostrar su nombre. La regla `Deny` es una red de seguridad: si por error intentáramos borrar un plato que aparece en algún pedido, `save()` daría error en lugar de dejar el historial con líneas sin plato.
- **El precio se copia en la línea de pedido**: si el total de un pedido se calculara con el precio actual del plato, al subir el precio cambiarían también los totales de los pedidos antiguos. Por eso, al añadir un plato al pedido, copiamos su precio en la línea, y los totales se calculan siempre con el precio de la línea.

Cuando tengas el modelo, **descomenta el contenido de los tres archivos de `Modelo`** (borra las líneas `/*` y `*/`). Ahora que existen las clases `Plato`, `Pedido` y `LineaPedido`, la app debería volver a compilar.

!!! info "Simplificaciones"
    Deberíamos usar tipos `Decimal` en los precios para evitar errores de redondeo, pero usaremos `Double` por simplicidad, ya que `Decimal` no se acepta directamente en Core Data y tendríamos que usar un *transformable*. Además, el tipo del plato debería ser un enumerado, pero estos tampoco se pueden almacenar directamente en Core Data (podríamos guardar un `String` y añadir en la extensión una propiedad calculada que lo convirtiera en enumerado).

## La carta desde el servidor (0.5 puntos)

Un problema habitual en las apps con Core Data es cómo rellenar la base de datos con datos que no crea el usuario, como aquí la carta del restaurante. Si la carta va dentro de la app, para cambiar un precio habría que publicar una nueva versión en la App Store. Por eso la descargaremos de un servidor.

En el servidor hay dos tipos de archivos JSON:

- `version.json`, muy pequeño, con el número de versión de la carta y el nombre del archivo que la contiene:

    ```json
    { "version": 1, "carta": "carta-v1.json" }
    ```

- El archivo de la carta, con un array de platos:

    ```json
    [
        {
            "codigo": 5,
            "nombre": "Pizza margarita",
            "descripcion": "Tomate, mozzarella fresca y albahaca. La de toda la vida",
            "precio": 8.5,
            "tipo": "Pizzas"
        },
        ...
    ]
    ```

Cada vez que arranca, la app descarga `version.json`. Solo si hay una versión más nueva que la que ya tiene, descarga la carta y actualiza la base de datos.

!!! info "En el mundo real"
    En lugar de un archivo de versión, también se pueden usar las cabeceras de caché de HTTP (`ETag`, `If-None-Match`): el servidor responde "no ha cambiado" sin enviar los datos. La idea es la misma: no descargar ni procesar lo que ya tenemos.

En `Persistencia/ActualizadorCarta.swift` ya tienes:

- Los `structs` `DatosVersion` y `DatosPlato`, que se corresponden con el contenido de los JSON. Las propiedades de `DatosPlato` tienen los mismos nombres y tipos que en la entidad `Plato`.
- Las URL del servidor, `urlBase` y `urlVersion`.
- Una función `descargar(_ url:)` que descarga un JSON y lo decodifica. Es genérica, así que hay que indicar el tipo del resultado:

    ```swift
    let version: DatosVersion = try await descargar(urlVersion)
    ```

**Implementa la función `actualizar()`**, donde está el comentario `//TODO`:

1. Descarga `version.json`.
2. Compara su versión con la preferencia de usuario `versionCarta`. `UserDefaults.standard.integer(forKey:)` devuelve 0 si la preferencia no existe, así que la primera vez siempre se descargará la carta. Si la versión del servidor no es mayor, termina.
3. Descarga la carta. Su URL es `urlBase.appending(path: version.carta)`.
4. Guarda los platos en Core Data **en un contexto en segundo plano** (`container.newBackgroundContext()` y `perform`), como vimos en la sesión de concurrencia. Con los pocos platos de este ejemplo no se notaría, pero una carta real podría tener muchos más, y no queremos bloquear la interfaz. Dentro del `perform`:
    - Obtén todos los platos que ya hay en la base de datos y **márcalos como no disponibles**.
    - Para cada plato del JSON, busca si ya existe uno con su `codigo`. Si no existe, créalo. Copia los datos del JSON y **márcalo como disponible**.
    - Guarda el contexto.

    Así, los platos que han desaparecido de la carta quedan como no disponibles, los que siguen se actualizan (por ejemplo, si han cambiado de precio) y los nuevos se crean. Si un plato retirado vuelve en una versión posterior, simplemente vuelve a estar disponible.

5. Solo si todo ha ido bien, guarda la nueva versión en la preferencia `versionCarta`. Si algo falla (por ejemplo, no hay red), la versión no cambia, y se volverá a intentar la próxima vez.

!!! info "Ayuda"
    - Para buscar cada plato por su código, en lugar de hacer una consulta por cada plato del JSON, haz una sola consulta con todos los platos y crea un diccionario indexado por código:

        ```swift
        let porCodigo = Dictionary(existentes.map { ($0.codigo, $0) },
                                   uniquingKeysWith: { primero, _ in primero })
        ```

    - Al crear el contexto, ponle `contextoBg.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy`. Si se ejecutaran dos actualizaciones a la vez (por ejemplo, la del arranque y una manual), las dos podrían crear el mismo plato. La restricción de unicidad lo impide, y la *merge policy* le dice a Core Data cómo resolver el conflicto en lugar de dar un error al guardar.

La función ya se llama al arrancar la app (en `RestauranteApp`). **Añade también una actualización manual**: en `CartaView`, añade a la lista el modificador `.refreshable`, que muestra el típico indicador de "desliza hacia abajo para actualizar" y ejecuta una clausura `async`. Dentro, simplemente llama a `ActualizadorCarta.actualizar()`.

Fíjate en que los platos descargados en segundo plano aparecen en la carta sin reiniciar la app. **¿Qué línea de `Persistence.swift` lo hace posible?** Respóndelo en la entrega.

Con la ayuda de la aplicación SimSim puedes echarle un vistazo a la base de datos de SQLite creada por Core Data para ver si están los registros. En SimSim selecciona la app `Restaurante` y luego la opción `Terminal` para abrir una terminal en la carpeta de la *app* en el simulador. Para ver la base de datos SQLite puedes hacer en esta terminal:

```bash
cd "Library/Application Support"
sqlite3 Restaurante.sqlite
##Debería aparecer el prompt de sqlite -> "sqlite>"
##Con esta orden puedes ver la estructura de la BD
.schema
##Las tablas tendrán el mismo nombre que las entidades de Core Data con una "Z" delante
##Por tanto puedes ver los platos con
select ZCODIGO, ZNOMBRE, ZPRECIO, ZDISPONIBLE from ZPLATO;
##Puedes salir de sqlite con .quit
```

Para forzar que se vuelva a descargar la carta tendrás que borrar las preferencias y la base de datos. Lo más sencillo es borrar la app del simulador, o usar la opción `Reset Application Data` de SimSim.

## La carta (0.5 puntos)

Esta parte de la *app* es la que muestra los platos y nos permite añadirlos al pedido. Está en `CartaView`.

### Listado de platos

**Muestra los platos disponibles agrupados en secciones según su tipo**, con el tipo como título de cada sección y, dentro de cada sección, los platos ordenados alfabéticamente. Para cada plato usa una `FilaPlato`, y borra la sección de ejemplo.

Por ahora, en la acción de "Añadir" de cada fila basta con un `print` del nombre del plato.

!!! info "Ayuda"
    Repasa la sección "Consultas en las vistas" de la sesión de consultas, en particular el apartado sobre secciones.

### Búsqueda de platos

**Implementa la búsqueda de platos**: la barra de búsqueda ya está en la vista, conectada a la variable `textoBusqueda`. Deben mostrarse los platos disponibles cuyo nombre **o** descripción contenga el texto buscado, sin distinguir mayúsculas/minúsculas ni acentos. Si el texto está vacío, deben mostrarse todos los platos disponibles.

El predicado lo construiremos en el modelo, no en la vista: **implementa en `Plato+Extras.swift` la función `predicado(busqueda:)`**, que devuelve el predicado según el texto buscado:

- Si el texto está vacío, solo la condición de que el plato esté disponible.
- Si no, esa condición combinada con la de búsqueda. Para combinar dos predicados con un "Y" lógico puedes usar `NSCompoundPredicate(andPredicateWithSubpredicates: [p1, p2])`.

Usa esta función tanto en el predicado inicial de la consulta de la carta como al cambiar el texto buscado.

Comprueba que las secciones se actualizan correctamente al buscar: si buscas "queso", solo deben aparecer las secciones que tengan algún plato que lo contenga.

Opcionalmente, puedes retardar la búsqueda para que no se lance en cada pulsación de tecla, como hiciste en la aplicación de notas.

## El pedido actual (0.75 puntos)

### El pedido actual en la base de datos

La forma más sencilla de guardar el pedido que el usuario está haciendo en cada momento (el "pedido actual") sería tenerlo en memoria. Pero esto tiene un problema: si el usuario cierra la app mientras está haciendo el pedido, lo pierde.

Aquí lo haremos de otra forma: **el pedido actual es el `Pedido` que no tiene fecha**. Mientras el usuario va añadiendo platos, el pedido está guardado en Core Data sin fecha; al realizarlo, le pondremos la fecha y pasará a ser un pedido realizado. Así, el pedido actual se conserva aunque se cierre la app, y para encontrarlo basta con una consulta: el pedido cuya fecha es `nil`.

### La lógica del pedido

**Implementa en las extensiones de `Modelo`** lo que tiene que ver con los pedidos. En la plantilla tienes estas declaraciones, con un `//TODO` en cada una:

```swift
extension Pedido {
    //las consultas que usarán las vistas
    static var actualRequest: NSFetchRequest<Pedido>      //el pedido sin fecha
    static var realizadosRequest: NSFetchRequest<Pedido>  //los que tienen fecha, del más reciente al más antiguo
    //busca el pedido actual y, si no hay ninguno, lo crea
    static func actual(en contexto: NSManagedObjectContext) -> Pedido
    //añade una unidad del plato al pedido
    func añadir(_ plato: Plato)
    //pone los datos de entrega y la fecha actual
    func realizar(direccion: String, telefono: String)
    //las líneas del pedido, ordenadas por el nombre del plato
    var lineasOrdenadas: [LineaPedido]
    //el importe total y el número de platos (sumando las cantidades)
    var total: Double
    var numPlatos: Int
}

extension LineaPedido {
    //las líneas de un pedido, ordenadas por el nombre del plato
    static func request(de pedido: Pedido) -> NSFetchRequest<LineaPedido>
    //el nombre del plato, o "" si no tiene
    var nombrePlato: String
    //cantidad * precio
    var importe: Double
}
```

Algunos detalles:

- `añadir(_:)`: si el plato **ya está** en el pedido, incrementa en 1 la cantidad de su línea. Si no, **crea una nueva `LineaPedido`** con cantidad 1, **copia el precio del plato** y asóciala con el plato y con el pedido. Para crear la línea en el mismo contexto que el pedido, usa `LineaPedido(context: managedObjectContext!)`.
- `total` y `numPlatos` se calculan a partir de las líneas, y el total usa **el precio de cada línea**, no el del plato.
- Recuerda: ninguna de estas funciones guarda el contexto.

!!! info "Ayuda"
    - La relación `lineasPedido` es de tipo `NSSet?`. Para trabajar con ella en Swift, conviértela en un `Set` y ordénalo:

        ```swift
        let lineas = lineasPedido as? Set<LineaPedido> ?? []
        ```

        Una vez tengas `lineasOrdenadas`, úsala en el resto de propiedades y métodos (por ejemplo, para buscar la línea de un plato en `añadir`).

    - Para ordenar las líneas por el nombre de su plato en una consulta, puedes usar `NSSortDescriptor(key: "plato.nombre", ascending: true)`.
    - Las consultas que use una `@FetchRequest` deben tener `sortDescriptors`, aunque solo vayan a devolver un objeto. Si no, la app fallará al mostrar la vista.

### Añadir un plato al pedido

En la acción del botón "Añadir" de cada fila de la carta, **añade el plato al pedido actual y guarda el contexto**. Con las funciones del modelo, son dos líneas:

```swift
Pedido.actual(en: contexto).añadir(plato)
contexto.guardar()
```

### Mostrar el pedido actual

La pestaña del pedido actual tiene dos vistas:

- `PedidoActualView` es la pestaña en sí. Debe consultar el pedido actual (usando `Pedido.actualRequest`) y, si existe, mostrar un `FormularioPedido` con él. Si no existe, debe mostrar la vista `pedidoVacio`, que ya está hecha.
- `FormularioPedido` recibe el pedido y muestra sus líneas, el total y los datos de entrega. Debe consultar las líneas de ese pedido (usando `LineaPedido.request(de:)`) y mostrar una `FilaLinea` por cada una (borra la de ejemplo). En la propiedad `total` de la vista, devuelve el total del pedido.

!!! note "Nuevo en SwiftUI: `@Binding`"
    Una variable `@State` pertenece a la vista que la declara. Cuando una subvista necesita leer **y modificar** una variable de estado de otra vista, la declara con `@Binding`: no guarda un valor propio, sino una "conexión" con la variable de la otra vista. Es lo mismo que hacen `TextField` o `Stepper` cuando les pasamos `$texto`, pero en una vista nuestra.

    ```swift
    struct Padre: View {
        @State private var volumen = 5

        var body: some View {
            VStack {
                Text("Volumen: \(volumen)")
                //le pasamos el binding con $
                ControlVolumen(volumen: $volumen)
            }
        }
    }

    struct ControlVolumen: View {
        @Binding var volumen: Int

        var body: some View {
            Button("Subir") {
                volumen += 1   //modifica la variable de Padre, que se redibuja
            }
        }
    }
    ```

    Si la subvista tiene su propio inicializador, el parámetro es de tipo `Binding<Int>` y se asigna a la propiedad con un guion bajo delante, igual que hacíamos con `_mensajes = FetchRequest(...)`:

    ```swift
    init(volumen: Binding<Int>) {
        _volumen = volumen
    }
    ```

    En el miniproyecto, `FormularioPedido` recibe así el `mensaje` de `PedidoActualView`: el mensaje tiene que vivir en la vista padre porque, al realizar o cancelar el pedido, el formulario desaparece y es la vista padre la que lo muestra.

!!! info "Ayuda"
    Para `FormularioPedido` tendrás que crear la consulta en el inicializador, como se explica en el apartado "Consultas que dependen de un parámetro" de la sesión de consultas. Además del pedido, el inicializador tendrá que recibir el *binding* del mensaje, y asignarlo a `_mensaje`. Al cambiar el inicializador, la `#Preview` de `FormularioPedido` dejará de compilar: bórrala (o, si quieres, crea un pedido de ejemplo en `PersistenceController.preview` y adáptala para usarlo).

    Al crear el `FormularioPedido` en `PedidoActualView`, añádele el modificador `.id(pedido.objectID)`. Así, cuando se realice un pedido y se cree otro nuevo, SwiftUI lo tratará como una vista distinta y empezará con los datos de entrega vacíos.

Comprueba que si añades platos en la carta y cambias a la pestaña "Tu pedido", aparecen, sin que hayas tenido que escribir código para actualizar la lista.

!!! warning "¿Por qué dos vistas?"
    Podría parecer más sencillo hacer una sola vista que consultara directamente las líneas del pedido actual, con el predicado `pedido.fecha == nil`. Pero no funcionaría bien: una `@FetchRequest` solo se entera de los cambios en los objetos de **su entidad**. Al realizar el pedido cambia la fecha del `Pedido`, pero las `LineaPedido` no cambian, así que la consulta de líneas no se volvería a evaluar y las líneas seguirían en pantalla. En cambio, una consulta de pedidos sí se entera de que el pedido ha cambiado de fecha.

### Cambiar la cantidad de un plato

Cuando el usuario cambia la cantidad con el `Stepper` de una fila, se ejecuta la clausura que se le pasa a `FilaLinea` con la nueva cantidad. **Actualiza la cantidad de la línea de pedido correspondiente y guarda el contexto**. El total debe actualizarse automáticamente.

> Para simplificar, la cantidad solo se puede mover entre 1 y 100: no se puede bajar a 0 para eliminar el plato.

### Realizar y cancelar el pedido

- Al pulsar "Realizar pedido", llama a `realizar(direccion:telefono:)` y guarda el contexto. Como el pedido ya tiene fecha, deja de ser el pedido actual, y en la pestaña debe aparecer la vista de pedido vacío con el mensaje "¡Tu pedido está en camino!". El siguiente plato que se añada creará un pedido nuevo.
- Al pulsar "Cancelar pedido", borra el pedido actual de Core Data y guarda el contexto. Si la regla de borrado en cascada está puesta correctamente, al borrar un pedido deberían borrarse automáticamente todas sus líneas.

Comprueba que si añades platos al pedido, detienes la app y la vuelves a ejecutar, el pedido actual sigue ahí.

## El historial (0.25 puntos)

En la pestaña "Historial" se deben mostrar los pedidos realizados por el usuario, del más reciente al más antiguo (usando `Pedido.realizadosRequest`). Está en `HistorialView`, y puedes diseñar la interfaz como desees.

- Muestra una fila por cada pedido realizado, con su fecha, el importe total y el número de platos pedidos. Gracias a las propiedades `total` y `numPlatos` de la extensión, no tendrás que calcular nada en la vista.
- Al pulsar sobre un pedido, se debe navegar a una pantalla de detalle que muestre sus líneas (plato, cantidad e importe de cada una), la dirección y el teléfono. Crea para ello una nueva vista en la carpeta `Historial`. Como un pedido realizado ya no cambia, aquí no hace falta una consulta: basta con `lineasOrdenadas`.

Comprueba que, al realizar un pedido, aparece inmediatamente en el historial, y que los pedidos cancelados no aparecen.

## La nueva carta

Hacia el final de la sesión publicaremos en el servidor la versión 2 de la carta. Cuando esté disponible, desliza hacia abajo en la carta para actualizarla y comprueba que:

- Los platos nuevos aparecen en la carta.
- Los platos retirados ya no aparecen en la carta, pero siguen apareciendo en los pedidos antiguos del historial.
- Los platos que han cambiado de precio muestran el nuevo precio en la carta, pero los totales de los pedidos antiguos no cambian.

**Opcional**: ¿qué pasa si se retira un plato que está en el pedido actual, todavía sin realizar? Una posibilidad es mostrar esa línea como "no disponible" en el formulario y no dejar realizar el pedido mientras esté. Tendrás que añadir un parámetro a `FilaLinea`.

## Para pensar: otras formas de resolverlo

La forma en que hemos resuelto los cambios en la carta no es la única. Una alternativa habitual es **copiar en la línea de pedido todos los datos del plato que necesitamos para el historial**: además del precio, también el nombre. Así, la línea es como un ticket: no depende del plato, y podríamos borrar de verdad los platos retirados con la regla `Nullify` (la línea se quedaría sin plato, pero con su nombre y su precio).

- **Marcar como no disponible** mantiene los datos del plato en un solo sitio y permite que un plato retirado vuelva a la carta sin perder su relación con los pedidos antiguos. A cambio, la base de datos va acumulando platos que ya no se usan.
- **Copiar los datos en la línea** convierte el pedido en un documento cerrado, que no cambia pase lo que pase con la carta. A cambio, duplica datos, y si quisiéramos más información del plato en el historial (la descripción, el tipo...), habría que copiarla también.

Nosotros hemos mezclado las dos: el plato no se borra, pero el precio sí se copia. El precio es un dato "económico" del momento del pedido y no debe cambiar nunca; si el nombre de un plato cambia (por ejemplo, para corregir una errata), que el historial muestre el nombre nuevo es aceptable.

**En la entrega, responde brevemente**: si hubiéramos borrado los platos retirados en lugar de marcarlos como no disponibles, ¿qué habría pasado con el historial si la regla de borrado de `Plato.lineasPedido` fuera `Nullify`? ¿Y si fuera `Cascade`?
