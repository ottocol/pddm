# 7. Miniproyecto · Restaurante  **2,5 puntos**

El objetivo es desarrollar una pequeña aplicación para gestionar pedidos *online* a un restaurante. La carta del restaurante se descarga de un servidor y se guarda en Core Data, junto con los pedidos que va haciendo el usuario. Usaremos buena parte de lo que hemos visto en el bloque: modelo de datos, restricciones de unicidad, consultas con secciones y búsqueda, relaciones, concurrencia...

Descomprime el ZIP de Moodle, abre `plantilla/Restaurante.xcodeproj` y ejecuta la app en el simulador de iOS 17. De momento puedes ignorar el error de conexión de la consola. Encontrarás tres pestañas con ejemplos que irás sustituyendo por datos de Core Data. Los dos archivos de la carta se descargan del servidor. Los pedidos se guardan en el dispositivo y la confirmación simula el envío al restaurante. Usa datos de entrega ficticios.

## Cómo está organizado el código

- **RestauranteApp y ContentView** preparan el arranque, el contexto del entorno y las tres pestañas.
- **Carta, Pedido e Historial** contienen las vistas. Declaran sus consultas con `@FetchRequest` o `@SectionedFetchRequest` y responden a las acciones del usuario.
- **Modelo** contiene extensiones de las entidades. Aquí implementarás las consultas reutilizables y reglas como qué ocurre al añadir dos veces el mismo plato.
- **Persistencia** contiene la pila de Core Data, el actualizador de la carta y el método `guardar()` del contexto.
- **FilaPlato y FilaLinea** reciben valores sencillos y una clausura para comunicar la acción del usuario. Puedes probarlas en las previews sin base de datos.

Busca los comentarios `TODO`. **Los métodos del modelo modifican objetos y quien los llama decide cuándo guardar.** Así una acción puede agrupar varios cambios en un solo guardado. En la interfaz, `contexto.guardar()` devuelve un booleano y revierte los cambios pendientes si falla.

!!! warning "Si modificas el modelo durante la práctica"
    Al editar directamente el modelo puedes dejar el almacén anterior en un formato incompatible. Si ocurre, elimina la app del simulador y vuelve a ejecutarla. Perderás también los pedidos y las preferencias. En una aplicación publicada se conservan las versiones del modelo necesarias para migrar los datos.

## El modelo de datos (0,50 puntos)

**En el proyecto abre el fichero `Restaurante.xcdatamodeld` y crea el siguiente modelo de datos**

Nuestro modelo de datos debe tener tres entidades, `Plato`, `Pedido` y `LineaPedido`. Esta última es la que relaciona los platos con los pedidos, guardando cuántas unidades de un plato se han incluido en un pedido y a qué precio.

> Lee la multiplicidad junto a cada entidad. Un pedido puede tener muchas líneas y cada línea pertenece, como máximo, a un pedido.

![Pedido y Plato se relacionan a través de LineaPedido](modelo_datos.png)

!!! info "Consejos"
    - Crea primero todas las entidades y después las relaciones, porque de otro modo no podrás especificar la entidad destino de cada relación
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
        *  `precio` de tipo `Double`. Es el precio del plato **al crear la línea**
    +  Relaciones
        *  `pedido`, relación "a uno" con destino `Pedido`. La inversa es la relación `lineasPedido`
        *  `plato`, relación "a uno" con destino `Plato`. La inversa es la relación `lineasPedido`

**Deja todos los atributos como opcionales**. En particular, la fecha de un pedido tiene que poder ser `nil`, ya que la usaremos para distinguir el pedido que el usuario está haciendo en este momento (todavía sin fecha) de los ya realizados (ver el apartado del pedido actual).

Dos de estas decisiones tienen que ver con que la carta **cambia con el tiempo**: el restaurante sube precios, añade platos y retira otros. Pero los pedidos ya realizados son un registro de lo que pasó, y no deberían cambiar.

- **Los platos nunca se borran**: cuando el restaurante retira un plato de la carta, lo marcamos como no disponible. Así, las líneas de los pedidos antiguos siguen apuntando a él y el historial puede mostrar su nombre. La regla `Deny` es una red de seguridad: si por error intentáramos borrar un plato que aparece en algún pedido, `save()` daría error en lugar de dejar el historial con líneas sin plato.
- **El precio se copia en la línea de pedido**: si el total de un pedido se calculara con el precio actual del plato, al subir el precio cambiarían también los totales de los pedidos antiguos. Por eso, al añadir un plato al pedido, copiamos su precio en la línea, y los totales se calculan siempre con el precio de la línea.

Cuando tengas el modelo, **descomenta el contenido de los tres archivos de `Modelo`** (borra las líneas `/*` y `*/`). Ahora que existen las clases `Plato`, `Pedido` y `LineaPedido`, la app debería volver a compilar.


!!! info "Dos decisiones para esta práctica"
    Deja las relaciones opcionales y utiliza `Nullify` en las dos relaciones que salen de `LineaPedido`. Mantén los tipos escalares para los números y el booleano. Usaremos `Double` por sencillez. Para importes monetarios también puedes utilizar céntimos enteros o el tipo Decimal de Core Data, representado por `NSDecimalNumber`.

## Importación concurrente y preferencias (0,50 puntos)

### Arranca el servidor en tu Mac

En esta práctica tú decides cuándo cambia la carta. Junto a la plantilla encontrarás la carpeta `servidor` con tres archivos JSON. En Terminal escribe `cd ` con un espacio al final, arrastra esa carpeta desde Finder y pulsa Intro. Ejecuta lo siguiente.

```bash
python3 -m http.server 8000 --bind 127.0.0.1
```

Deja abierta esa terminal. Desde Safari del simulador abre [version.json](http://localhost:8000/version.json). Al principio verás este contenido.

```json
{"version": 1}
```

Cuando quieras publicar la carta modificada, cambia el 1 por un 2 con un editor de texto y guarda el archivo. No reinicies Python. En la app, desliza hacia abajo desde el principio de la lista. Para volver a la original repite el proceso con el 1. Al terminar la práctica, detén el servidor con Ctrl+C.

!!! tip "Si no ves el JSON"
    Un error 404 suele indicar que has arrancado el servidor en otra carpeta. Comprueba con `pwd` y `ls` que estás en la que contiene los tres JSON. Si el puerto está ocupado, comprueba si ya tienes el servidor abierto en otra terminal. En un iPhone físico, `localhost` sería el propio teléfono.

En `Persistencia/ActualizadorCarta.swift` ya tienes la descarga del número de versión y de la carta correspondiente, `carta-v1.json` o `carta-v2.json`. El arranque y el gesto de actualización ya llaman a `actualizar(en:)`. Mientras no implementes el guardado verás un error provisional en la consola. Cada elemento tiene esta forma.

```json
{"codigo": 5, "nombre": "Pizza margarita", "descripcion": "Tomate, mozzarella fresca y albahaca. La de toda la vida", "precio": 8.5, "tipo": "Pizzas"}
```

El código identifica al mismo plato entre versiones. La disponibilidad se deduce de su presencia en la carta. El actualizador ignora nuevas peticiones mientras hay una importación en curso.

### Guardar los platos

Implementa `guardar(_:en:)` y retira el error provisional. Crea un contexto privado con `container.newBackgroundContext()`. Dentro de un único `try await contextoBg.perform { ... }` realiza estos pasos.

1. Consulta los platos almacenados y márcalos todos como no disponibles.
2. Para cada dato recibido busca el objeto con el mismo código o crea uno si no existe.
3. Copia sus cinco campos y márcalo como disponible. De este modo un plato retirado puede reaparecer sin perder sus relaciones.
4. Ejecuta `try contextoBg.save()`. Deja que el error llegue a `actualizar(en:)`. El método auxiliar de la interfaz captura los errores y aquí necesitamos propagarlos.

!!! tip "Una sola consulta"
    Puedes indexar los objetos de la consulta inicial por código dentro de `perform`. No pases objetos gestionados de un contexto a otro.

    ```swift
    let porCodigo = Dictionary(existentes.map { ($0.codigo, $0) },
                               uniquingKeysWith: { primero, _ in primero })
    ```

### Recordar la versión instalada

Usa siempre la clave `ActualizadorCarta.claveVersion` y las preferencias estándar.

1. En `actualizar(en:)`, antes de descargar la carta, lee la versión instalada de `UserDefaults.standard` con `integer(forKey:)`. El valor inicial es 0. Si coincide con la publicada, termina sin descargar los platos. Si son distintas, continúa incluso cuando la versión publicada sea menor.
2. Guarda en las preferencias el número de versión solo después de que termine correctamente la escritura en Core Data. Si falla la red o el guardado, la próxima actualización debe volver a intentarlo.
3. En `CartaView`, sustituye la constante provisional por una propiedad `@AppStorage` con valor inicial 0. El título ya usa esa propiedad.

**Comprueba el resultado.** Antes de implementar la lista seguirás viendo la pizza de ejemplo. Comprueba el título y la consola. Con SimSim puedes abrir una terminal en los datos de la app y ejecutar lo siguiente.

```bash
cd "Library/Application Support"
sqlite3 Restaurante.sqlite
```

En SQLite, ejecuta la consulta y sal con `.quit`.

```sql
SELECT ZCODIGO, ZNOMBRE, ZPRECIO, ZDISPONIBLE FROM ZPLATO;
```

## La carta (0,40 puntos)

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

## El pedido actual (0,75 puntos)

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
    static func actual(en contexto: NSManagedObjectContext) throws -> Pedido
    //añade una unidad del plato al pedido
    func añadir(_ plato: Plato)
    //pone los datos de entrega y la fecha actual
    func realizar(direccion: String, telefono: String)
    //las líneas del pedido, ordenadas por el nombre del plato
    var lineas: Set<LineaPedido>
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

En `actual(en:)` utiliza `try` para propagar los errores de consulta. Crea un pedido únicamente si la consulta funciona y no encuentra ninguno.

Algunos detalles:

- `añadir(_:)`: si el plato **ya está** en el pedido, incrementa en 1 la cantidad de su línea hasta un máximo de 100. Conserva su precio inicial incluso si cambia la carta entre dos pulsaciones. Si no, **crea una nueva `LineaPedido`** con cantidad 1, **copia el precio del plato** y asóciala con el plato y con el pedido. Para crear la línea en el mismo contexto que el pedido, usa `LineaPedido(context: managedObjectContext!)`.
- `total` y `numPlatos` se calculan a partir de las líneas, y el total usa **el precio de cada línea**, no el del plato.
- Recuerda: ninguna de estas funciones guarda el contexto.

!!! info "Ayuda"
    - La relación `lineasPedido` es de tipo `NSSet?`. Para trabajar con ella en Swift, conviértela en un `Set`:

        ```swift
        let lineas = lineasPedido as? Set<LineaPedido> ?? []
        ```

        Usa `lineas` para buscar y calcular los totales. Reserva `lineasOrdenadas` para presentar los datos.

    - Para ordenar las líneas por el nombre de su plato en una consulta, puedes usar `NSSortDescriptor(key: "plato.nombre", ascending: true)`.
    - Las consultas que use una `@FetchRequest` deben tener `sortDescriptors`, aunque solo vayan a devolver un objeto. Si no, la app fallará al mostrar la vista.

### Añadir un plato al pedido

En la acción del botón "Añadir" de cada fila de la carta, **añade el plato al pedido actual y guarda el contexto**. Si la consulta falla, muestra el error en la consola.

```swift
do {
    let pedido = try Pedido.actual(en: contexto)
    pedido.añadir(plato)
    contexto.guardar()
} catch {
    print(error)
}
```

### Mostrar el pedido actual

La pestaña del pedido actual tiene dos vistas:

- `PedidoActualView` es la pestaña en sí. Debe consultar el pedido actual (usando `Pedido.actualRequest`) y, si existe, mostrar un `FormularioPedido` con él. Si no existe, debe mostrar la vista `pedidoVacio`, que ya está hecha.
- `FormularioPedido` recibe el pedido y muestra sus líneas, el total y los datos de entrega. Debe consultar las líneas de ese pedido (usando `LineaPedido.request(de:)`) y mostrar una `FilaLinea` por cada una (borra la de ejemplo). En la propiedad `total` de la vista, devuelve el total del pedido.

### ¿Dónde guardamos la confirmación?

Al cancelar o realizar un pedido, el formulario desaparece. El mensaje debe seguir visible. ¿Cómo puede el formulario modificar el mensaje que conserva la vista padre?

!!! note "Nuevo en SwiftUI · `@Binding`"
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

    Sustituye el `@State` provisional de `mensaje` en `FormularioPedido` por un `@Binding` de tipo `String`. Conserva el `@State` de `PedidoActualView` y pasa `$mensaje` desde allí. Recuerda que el mensaje tiene que vivir en la vista padre porque, al realizar o cancelar el pedido, el formulario desaparece y es la vista padre la que lo muestra.

!!! info "Ayuda"
    Para `FormularioPedido` tendrás que crear la consulta en el inicializador, como se explica en el apartado "Consultas que dependen de un parámetro" de la sesión de consultas. Además del pedido, el inicializador tendrá que recibir el *binding* del mensaje, y asignarlo a `_mensaje`. Al cambiar el inicializador, la `#Preview` de `FormularioPedido` dejará de compilar: bórrala (o, si quieres, crea un pedido de ejemplo en `PersistenceController.preview` y adáptala para usarlo).

    Al crear el `FormularioPedido` en `PedidoActualView`, añádele el modificador `.id(pedido.objectID)`. Así, cuando se realice un pedido y se cree otro nuevo, SwiftUI lo tratará como una vista distinta y empezará con los datos de entrega vacíos.

Comprueba que si añades platos en la carta y cambias a la pestaña "Tu pedido", aparecen, sin que hayas tenido que escribir código para actualizar la lista.

!!! warning "¿Por qué dos vistas?"
    Podría parecer más sencillo hacer una sola vista que consultara directamente las líneas del pedido actual, con el predicado `pedido.fecha == nil`. Pero no funcionaría bien: una consulta de líneas no garantiza que se actualice al cambiar únicamente un objeto relacionado. Al realizar el pedido cambia la fecha del `Pedido`, pero las `LineaPedido` no cambian, así que la consulta de líneas no se volvería a evaluar y las líneas seguirían en pantalla. En cambio, una consulta de pedidos sí se entera de que el pedido ha cambiado de fecha.

### Cambiar la cantidad de un plato

Cuando el usuario cambia la cantidad con el `Stepper` de una fila, se ejecuta la clausura que se le pasa a `FilaLinea` con la nueva cantidad. Convierte entre `Int16` en el modelo e `Int` en la fila. **Actualiza la cantidad de la línea de pedido correspondiente y guarda el contexto**. El total debe actualizarse automáticamente.

> Para simplificar, la cantidad solo se puede mover entre 1 y 100: no se puede bajar a 0 para eliminar el plato.

### Realizar y cancelar el pedido

- Al pulsar "Realizar pedido", llama a `realizar(direccion:telefono:)` y guarda el contexto. Como el pedido ya tiene fecha, deja de ser el pedido actual, y en la pestaña debe aparecer la vista de pedido vacío con el mensaje "¡Tu pedido está en camino!". El siguiente plato que se añada creará un pedido nuevo.
- Al pulsar "Cancelar pedido", borra el pedido actual de Core Data y guarda el contexto. Si la regla de borrado en cascada está puesta correctamente, al borrar un pedido deberían borrarse automáticamente todas sus líneas.

Asigna el mensaje solo si `contexto.guardar()` devuelve `true`. Al cancelar, el mensaje será «Pedido cancelado». La dirección y el teléfono son estado local hasta confirmar el pedido.

Comprueba que si añades platos al pedido, detienes la app y la vuelves a ejecutar, el pedido actual sigue ahí.


## Historial (0,20 puntos)

En `HistorialView` declara la consulta con `Pedido.realizadosRequest`. Activa el bloque de la lista, elimina la fila provisional y completa los textos de fecha, número total de unidades e importe. La navegación ya está preparada.

En `DetallePedidoView` quita el comentario exterior. Sustituye el array vacío del `ForEach` por las líneas ordenadas del pedido. Muestra cantidad, nombre e importe de cada línea. Aprovecha el formato `.formatted(.currency(code: "EUR"))`. La pantalla ya indica si el plato se ha retirado.

## Pruebas y entrega (0,15 puntos)

Para reproducir los recuentos iniciales, empieza con la app recién instalada y el servidor en la v1. Si ya probaste la v2, habrá 22 platos almacenados aunque vuelvas a la v1. Ejecuta las pruebas en orden y contrasta tus resultados con la tabla.

| Acción | Resultado esperado |
|---|---|
| Arranca con la v1 y desliza para actualizar sin cambios | 20 platos disponibles en 6 secciones. En la segunda consulta solo se pide `version.json` |
| Busca «queso» y después «tiramisu» | Tres coincidencias y después una. Limpia la búsqueda |
| Añade dos veces el entrecot y reinicia | Una línea con dos unidades, 37,00 € en total |
| Cambia la cantidad a tres y cancela | El total pasa a 55,50 € y después desaparecen el pedido y sus líneas |
| Pide un entrecot y una Hamburguesa Royal y confirma | El historial muestra 38,40 € |
| Guarda `{"version": 2}` y desliza para actualizar | 22 platos almacenados y 20 disponibles. El entrecot cuesta 19,50 € y la hamburguesa desaparece de la carta |
| Abre el detalle del pedido anterior | Sigue sumando 38,40 € e incluye la hamburguesa retirada |
| Reinicia, vuelve a escribir `{"version": 1}` y desliza para actualizar | Al reiniciar se conserva la v2. Al volver a la v1 reaparece la hamburguesa |
| Para Python con Ctrl+C e intenta actualizar | La carta y el historial siguen accesibles. Reinicia Python para seguir trabajando |

Entrega el proyecto y responde brevemente a estas preguntas. Indica qué observaste al cambiar la carta.

1. Compara el registro de peticiones al refrescar sin cambios y al volver de la v2 a la v1. ¿Por qué no se duplican platos en cada caso? Distingue la comprobación de versión, la búsqueda por código y la restricción de unicidad.
2. ¿Qué línea de `Persistence.swift` permite que la interfaz incorpore los cambios del contexto privado? ¿Qué esperarías ver en SQLite y en pantalla si la desactivaras?
3. ¿Por qué guardamos la versión después de guardar los platos? ¿Qué podría ocurrir si fallase el guardado y ya hubiéramos cambiado la preferencia?
4. Si borráramos la hamburguesa en lugar de retirarla, ¿qué ocurriría con la línea y el total del pedido antiguo con `Nullify`? ¿Y con `Cascade`?

### Ampliaciones opcionales

- Permite eliminar una línea y decide qué hacer cuando se quite la última.
- Impide confirmar un pedido que incluya platos retirados. Identifica las líneas afectadas y permite quitarlas. Comprueba qué vista observa los cambios de `Plato.disponible`.

### Para pensar

Si el restaurante corrige el nombre de un plato, el historial mostrará el nuevo nombre y conservará el precio original. Si necesitáramos una copia exacta del ticket, ¿qué otros datos guardarías en la línea?
