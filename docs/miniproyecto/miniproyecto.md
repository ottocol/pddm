# 7. Miniproyecto · Restaurante **2,5 puntos**

El objetivo es desarrollar una pequeña aplicación para gestionar pedidos *online* a un restaurante. Para ello almacenaremos los datos de la carta y de los pedidos realizados por el usuario en Core Data.

Descárgate la plantilla de la aplicación desde moodle, aquí está ya implementada la mayor parte de la interfaz. El proyecto Xcode está en la carpeta `Plantilla` y se llama `Restaurante`. Ejecuta la app en el simulador. De momento puedes ignorar el "error al importar la carta" de la consola. Encontrarás tres pestañas con código de ejemplo que irás sustituyendo por el real.

## Cómo está organizado el código

- **RestauranteApp y ContentView** preparan el arranque, el contexto del entorno y las tres pestañas.
- **Carta, Pedido e Historial** contienen las vistas. Declaran sus consultas con `@FetchRequest` o `@SectionedFetchRequest` y responden a las acciones del usuario.
- **Modelo** contiene extensiones de las entidades. Aquí implementarás las consultas reutilizables y reglas como qué ocurre al añadir dos veces el mismo plato.
- **Persistencia** contiene el *stack* de Core Data, el actualizador de la carta y el método `guardar()` del contexto.
- **FilaPlato y FilaLinea** muestran los platos en la carta y las líneas de pedido respectivamente.

Busca los comentarios `//TODO:` para saber qué código debes completar.


## El modelo de datos (0,50 puntos)

!!! warning "Si modificas el modelo una vez añadidos datos"
    En principio la edición del modelo de datos se hace antes de añadirlos, pero si tienes que hace algún cambio cuando ya haya datos, puedes dejar el almacén en un formato incompatible. Si ocurre, elimina la app del simulador y vuelve a ejecutarla. Perderás también los datos. En una aplicación real publicada en la App Store la modificación se haría con una migración, para conservar los datos ya introducidos.

**En el proyecto, abre el fichero `Restaurante.xcdatamodeld` y crea el siguiente modelo de datos**

Nuestro modelo de datos debe tener tres entidades, `Plato`, `Pedido` y `LineaPedido`. Esta última es la que relaciona los platos con los pedidos, guardando cuántas unidades de un plato se han incluido en un pedido y a qué precio.

> Mira la multiplicidad en el diagrama. Un pedido puede tener muchas líneas y cada línea pertenece, como máximo, a un pedido.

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
        *  `precio` de tipo `Double`. Es el precio del plato **al crear la línea** (lo guardamos aquí porque luego puede cambiar en la carta)
    +  Relaciones
        *  `pedido`, relación "a uno" con destino `Pedido`. La inversa es la relación `lineasPedido`. Recuerda que es necesario fijar la inversa de la relación. Puedes dejar `nullify` en la regla de borrado.
        *  `plato`, relación "a uno" con destino `Plato`. La inversa es la relación `lineasPedido`. Puedes dejar `nullify` en la regla de borrado.

**Deja todos los atributos como opcionales**. En particular, la fecha de un pedido tiene que poder ser `nil`, ya que la usaremos para distinguir el pedido que el usuario está haciendo en este momento (todavía sin fecha) de los ya realizados (ver el apartado del pedido actual).


!!! info "Decisiones tomadas en el modelo de datos"
Algunas de estas decisiones tienen que ver con que la carta **cambia con el tiempo**: el restaurante sube precios, añade platos y retira otros. Pero los pedidos ya realizados son un registro de lo que pasó, y no deberían cambiar. Por eso guardamos el precio en cada línea de pedido.

Además aunque la carta cambie, **los platos nunca se borran**: cuando el restaurante retira un plato de la carta, simplemente lo marcamos como no disponible. Así, las líneas de los pedidos antiguos siguen apuntando a él y el historial puede mostrar su nombre. La regla `Deny` es una red de seguridad: si por error intentáramos borrar un plato que aparece en algún pedido, `save()` daría error en lugar de dejar el historial con líneas sin plato.

Por último, para evitar errores de redondeo en los pedidos probablemente deberíamos usar el tipo `Decimal` para los precios, o guardar el precio como un entero en céntimos, pero así simplificamos la aplicación.


Cuando tengas el modelo terminado, **descomenta el contenido de los tres archivos de la carpeta `Modelo`** (borra las líneas `/*` y `*/`). Ya deberían haberse generado las clases `Pedido`, `Plato` y `LineaPedido` y la app debería compilar, pero si no lo hace prueba a hacer un `File > Save` del modelo de datos o un `Product > Clean Build Folder...` seguido de un `Product > Build`.


## Importación concurrente y preferencias (0,50 puntos)

### El servidor web con la carta

La app descarga los platos de la carta de un servidor web. Para que tú puedas controlarla usaremos un servidor en tu propio Mac. Junto a la plantilla encontrarás la carpeta `servidor` con tres archivos JSON. En Terminal escribe `cd ` con un espacio al final, arrastra esa carpeta desde Finder para obtener la trayectoria hasta ella y pulsa Intro. Ejecuta lo siguiente.

```bash
python3 -m http.server 8000 --bind 127.0.0.1
```

Deja abierta esa terminal. Desde el navegador abre por ejemplo [carta-v1.json](http://localhost:8000/carta-v1.json) (http://localhost:8000/carta-v1.json). Cada plato tiene esta forma en el json:

```json
{"codigo": 5, "nombre": "Pizza margarita", "descripcion": "Tomate, mozzarella fresca y albahaca. La de toda la vida", "precio": 8.5, "tipo": "Pizzas"}
```

El código identifica al mismo plato entre versiones de la carta. La disponibilidad se deduce de su presencia en el archivo, los ya no disponibles no aparecen en el json.

!!! tip "Si no ves el JSON"
    Un error 404 suele indicar que has arrancado el servidor en otra carpeta. Comprueba con `pwd` y `ls` que estás en la que contiene los tres JSON. Si el puerto está ocupado, comprueba si ya tienes el servidor abierto en otra terminal. 

La versión actual de la carta está en el archivo `version.json`. Ahora mismo es la 1, lo que quiere decir que el archivo con los platos es `carta-v1.json`. Cuando quieras publicar la carta modificada, cambia el 1 por un 2 en `version.json` con un editor de texto y guarda el archivo. No reinicies Python. En la app, para recargar la carta desliza hacia abajo desde el principio de la lista. Para volver a la original repite el proceso con el 1.


En la plantilla, la importación de los platos se hace en `Persistencia/ActualizadorCarta.swift`. Aquí ya tienes implementado el *parseo* del número de versión y la lectura del json correspondiente, dentro del método `actualizar(en:)`. Este método se llama en el arranque de la app y cuando haces un *pull* de la carta para forzar el refresco. Lo que falta por hacer son dos cosas, guardar los datos leídos en Core Data y gestionar en las preferencias de usuario la versión actual de la carta (para saber si tenemos que actualizar datos o no).

### Guardar los platos

Este método tiene que "fusionar" los platos que haya ahora mismo en Core Data con los de la carta actual. Inicialmente marcamos todos los que están ahora en Core Data como no disponibles. Y ahora recorremos la carta actual, si un plato ya está en Core Data (lo sabemos por el código) debemos actualizar los datos, ya que puede cambiar el precio, descripción e incluso el nombre y lo marcamos como disponible. Si no está en Core Data lo añadimos y también como disponible.  La primera vez que se ejecuta la app no habrá ningún plato en Core Data pero el procedimiento es el mismo.

**Implementa el código de `guardar(_:en:)`** (elimina el `throw`). Este método recibe como primer parámetros los datos de los platos, que ya están leídos del JSON en un array de `structs` `DatosPlato` pero todavía no están guardados en Core Data, esa es tu misión. 

Aunque son pocos platos, para no bloquear la interfaz lo mejor es hacerlo en un contexto en *background*. Crea un contexto de este tipo `contextoBg` con `container.newBackgroundContext()`. Dentro de un único `try await contextoBg.perform { ... }` realiza estos pasos.

1. Consulta los platos almacenados en Core Data y márcalos todos como no disponibles (crea una *fetch request* para los platos, obtenlos y con un bucle pon su campo disponible a `false`)
2. Para cada plato leído del JSON (parámetro `platos`)  busca si en los almacenados en Core Data ya hay un plato con el mismo código o crea uno nuevo si no existe. Para buscar por código puedes usar un diccionario:

```swift
    //existentes serían los platos que hay ahora mismo en Core Data
    let platosPorCodigo = Dictionary(existentes.map { ($0.codigo, $0) },
                               uniquingKeysWith: { primero, _ in primero })
    //ahora si hay un plato con el código "cod" estaría en platosPorCodigo[cod]. 
    //Si esto es nil, no hay un plato en Core Data con ese código 
    //y tendrías que crearlo tú con Plato(context:)                         
    ```
3. Copia sus cinco campos y márcalo como disponible.
4. Ejecuta `try contextoBg.save()` para guardar los cambios. No hace falta que pongas `catch`aquí, deja que el error llegue a `actualizar(en:)`. Ese método ya los captura.
   
Aunque implementes correctamente este método los platos todavía no aparecerán en pantalla, si quieres comprobar que están leyéndose imprime algún dato en la consola con `print`.

Puedes ver los datos en la base de datos de Core Data. Con SimSim puedes abrir una terminal en el directorio de datos de la app y ejecutar lo siguiente.

```bash
cd "Library/Application Support"
sqlite3 Restaurante.sqlite
```

En SQLite, ejecuta la consulta, deberían aparecer los platos que están en Core Data (sal con `.quit`).

```sql
SELECT * FROM ZPLATO;
```

### Recordar la versión instalada

Ahora mismo la carta se importa del servidor cada vez que arrancamos la app o hacemos el gesto de *pull-to-refresh* en la carta, pero no tiene sentido importarla si es la misma versión que ya tenemos. Podemos guardar el número de versión como una preferencia de usuario en la app, y solo importar la carta si el que está en el servidor no coincide.

En `ActualizadorCarta` ya hay un valor `claveVersion` que puedes usar como nombre de la preferencia.

!!! tip "Apuntes sobre preferencias"
    Tienes más detalles sobre las preferencias de usuario en la sección 1.5 de los apuntes. En [Acceder a las preferencias](https://ottocol.github.io/pddm/persistencia_basica/1.4_preferencias/#preferencias-en-swiftui-appstorage) tienes cómo leerlas desde código Swift y en [Preferencias en SwiftUI](https://ottocol.github.io/pddm/persistencia_basica/1.4_preferencias/#preferencias-en-swiftui-appstorage) cómo acceder de forma sencilla desde una vista SwiftUI con `@AppStorage`. 


1. En `actualizar(en:)`, antes de descargar la carta, lee la versión instalada de `UserDefaults.standard` con `integer(forKey:)`. El valor inicial es 0. Si coincide con la publicada, termina sin descargar los platos. Si son distintas, continúa.
2. Guarda en las preferencias el número de versión solo después de que termine correctamente la escritura en Core Data. Si falla la red o el guardado, la próxima actualización debe volver a intentarlo.
3. En `CartaView`, el título muestra la versión de la carta si no es 0, de momento es una constante `versionCarta` que vale 0 y por eso no aparece nada. Cambia la constante por variable, anótala con `@AppStorage` y la preferencia de usuario y debería aparecer en el título cuando se cargue.

**Comprueba el resultado ejecutando la app en el simulador** El título debería cambiar a la versión actual de la carta. Todavía no verás los datos de los platos en pantalla, solo la pizza de ejemplo.

## La carta (0,40 puntos)

Esta parte de la *app* es la que muestra los platos y nos permite buscar platos y añadirlos al pedido. Está en `CartaView`.

### Listado de platos

En la línea 8 de `CartaView` **crea una `@SectionedFetchRequest` que muestre los platos agrupados en secciones según su tipo**, con el tipo como título de cada sección y, dentro de cada sección, los platos ordenados alfabéticamente. Para mostrar cada plato usa una `FilaPlato`, y borra la sección de ejemplo.

!!! tip "Consulta los apuntes"
    Repasa el apartado ["Secciones"](https://ottocol.github.io/pddm/consultas/3_consultas_en_vistas/#secciones) para ver cómo crear un `@SectionedFetchRequest` y cómo mostar los datos con dos `ForEach` anidados.

En el `List` sustituye el `Section` que hay ahora fijo en la plantilla por dos bucles `ForEach`anidados que vayan repitiendo `Section` y dentro de cada sección, la vista `FilaPlato`. Esta vista ya está implementada, y muestra los datos del plato con el formato adecuado y el botón para añadir al pedido. A `FilaPlato` tienes que pasarle los datos del plato (nombre, descripción, precio) y un bloque de código "alAñadir" que se ejecutará cuando pulses el botón "Añadir", de momento puedes pasarle `{ return true}` (así indicas que la acción ha tenido éxito y se ejecutará la pequeña animación del botón).

### Búsqueda de platos

**Implementa la búsqueda de platos**: la barra de búsqueda ya está en la vista, conectada a la variable `textoBusqueda`. Deben mostrarse los platos disponibles cuyo nombre o descripción contenga el texto buscado, sin distinguir mayúsculas/minúsculas ni acentos. Si el texto está vacío, deben mostrarse todos los platos disponibles.

Seguimos dos pasos:

1. **Implementar la lógica de la búsqueda:** el predicado de búsqueda, como es parte de la lógica de negocio, lo construiremos en el modelo, no en la vista: implementa en `Plato+Extras.swift` la función `predicado(busqueda:)`, que devuelve un `NSPredicate` según el texto buscado:

!!! tip "Consulta los apuntes"

    En el apartado ["Operadores"](https://ottocol.github.io/pddm/consultas/1_predicados/#parametros) del tema de Consultas en Core Data, tienes ejemplos de cómo buscar con condiciones lógicas y parámetros.

- Si el texto de búsqueda está vacío (`isEmpty`) o son solo espacios/blancos (para obtener la cadena sin espacios/blancos puedes usar `trimmingCharacters(in: .whitespaces)`) devuelve un predicado que compruebe simplemente que el plato esté disponible.
- Si no, un predicado que compruebe que el plato esté disponible y que el texto buscado aparezca en el nombre o en la descripción del plato.

2. **Disparar la búsqueda en la pantalla de carta:**

Al `.searchable` de `CartaView` añádele detrás la tarea a ejecutar cuando se escriba en la barra de búsqueda:

```swift
.searchable(text: $textoBusqueda, prompt: "Buscar platos")
.task(id: textoBusqueda) {
    //búsqueda retardada: si se escribe otra letra antes de 0.3 s,
    //esta tarea se cancela y empieza otra
    try? await Task.sleep(for: .milliseconds(300))
    if Task.isCancelled { return }
    //Cambia "platos" por COMO HAYAS LLAMADO A LA VARIABLE del @SectionedFetchRequest
    platos.nsPredicate = Plato.predicado(busqueda: textoBusqueda)
}
```

Comprueba que los datos se actualizan correctamente al buscar, mostrando solo los que cumplen la condición.

## El pedido actual (0,75 puntos)

### El pedido actual en la base de datos

La forma más sencilla de guardar el pedido que el usuario está haciendo en cada momento (el "pedido actual") sería tenerlo en memoria. Pero esto tiene un problema: si el usuario cierra la app mientras está haciendo el pedido, lo pierde.

Así que lo haremos de otra forma: **el pedido actual es el `Pedido` que no tiene fecha**. Mientras el usuario va añadiendo platos, el pedido está guardado en Core Data sin fecha; al realizarlo, le pondremos la fecha y pasará a ser un pedido realizado. Así, el pedido actual se conserva aunque se cierre la app, y para encontrarlo basta con una consulta: el pedido cuya fecha es `nil`.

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
    func añadir(_ plato: Plato) -> Bool
    func eliminar(_ linea: LineaPedido)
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

- `añadir(_:)` devuelve `true` al añadir una unidad y `false` si ya hay 100. Si el plato **ya está** en el pedido, incrementa en 1 la cantidad de su línea hasta un máximo de 100. Conserva su precio inicial incluso si cambia la carta entre dos pulsaciones. Si no, **crea una nueva `LineaPedido`** con cantidad 1, **copia el precio del plato** y asóciala con el plato y con el pedido. Para crear la línea en el mismo contexto que el pedido, usa `LineaPedido(context: managedObjectContext!)`.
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
    guard pedido.añadir(plato) else { return false }
    return contexto.guardar()
} catch {
    print(error)
    return false
}
```

La animación ya está implementada en `FilaPlato`. La clausura debe devolver `true` solo cuando se haya guardado la unidad. Prueba a subir la cantidad a 100 en el pedido y pulsa de nuevo «Añadir» en la carta. El icono debe quedarse quieto y la cantidad debe seguir en 100.

### Contador de la pestaña

Cuando hayas implementado `actualRequest` y `numPlatos`, descomenta el bloque de `actualizarContador()` en `ContentView.swift`. El contador ya está programado. Al aparecer la vista y al guardar el contexto principal, consulta el pedido en curso y suma las unidades. Pulsa dos veces «Añadir» en un mismo plato sin salir de la carta. En la pestaña «Tu pedido» debe aparecer un 2 aunque solo haya una línea. Al llegar a cero, el contador desaparece.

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

### Modificar cantidades y eliminar platos

En `FormularioPedido`, conserva el modificador `.swipeActions` de la fila de ejemplo al construir el `ForEach`. El usuario puede quitar un plato de dos maneras.

- Con el `Stepper`, bajar de una unidad a cero. Si la nueva cantidad está entre 1 y 100, convierte el `Int` a `Int16`, actualiza la línea y guarda el contexto. Si llega a 0, llama a `eliminarLinea(linea)` sin guardar una cantidad cero.
- Deslizar la fila hacia la izquierda y pulsar «Eliminar». Llama al mismo método para retirar todas las unidades del plato de golpe.

Implementa la regla de negocio en `Pedido.eliminar(_:)`. Si quedan otras líneas, borra solo la seleccionada. Si es la última, elimina el pedido y deja que la regla `Cascade` borre su línea. Conserva el objeto `Plato` de la carta.

Descomenta y completa `eliminarLinea(_:)` en el formulario. Llama al método del pedido, guarda el contexto y, si el guardado tiene éxito, limpia `mensaje` para que no reaparezca una confirmación anterior. Comprueba el total y el contador después de cada operación.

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
| Añade una hamburguesa y desliza el entrecot para eliminarlo | El contador pasa de 3 a 1 y quedan 19,90 € |
| Baja la hamburguesa a cero | Desaparecen el contador y el pedido. La carta conserva ambos platos |
| Añade un entrecot, sube a tres y cancela | El total pasa a 55,50 € y después desaparecen el contador, el pedido y sus líneas |
| Pide un entrecot y una Hamburguesa Royal y confirma | El historial muestra 38,40 € y el contador desaparece |
| Guarda `{"version": 2}` y desliza para actualizar | 22 platos almacenados y 20 disponibles. El entrecot cuesta 19,50 € y la hamburguesa desaparece de la carta |
| Abre el detalle del pedido anterior | Sigue sumando 38,40 € e incluye la hamburguesa retirada |
| Reinicia, vuelve a escribir `{"version": 1}` y desliza para actualizar | Al reiniciar se conserva la v2. Al volver a la v1 reaparece la hamburguesa |
| Para Python con Ctrl+C e intenta actualizar | La carta y el historial siguen accesibles. Reinicia Python para seguir trabajando |

Entrega el proyecto y responde brevemente a estas preguntas. Indica qué observaste al cambiar la carta.

1. Compara el registro de peticiones al refrescar sin cambios y al volver de la v2 a la v1. ¿Por qué no se duplican platos en cada caso? Distingue la comprobación de versión, la búsqueda por código y la restricción de unicidad.
2. ¿Qué línea de `Persistence.swift` permite que la interfaz incorpore los cambios del contexto privado? ¿Qué esperarías ver en SQLite y en pantalla si la desactivaras?
3. ¿Por qué guardamos la versión después de guardar los platos? ¿Qué podría ocurrir si fallase el guardado y ya hubiéramos cambiado la preferencia?
4. Si borráramos la hamburguesa en lugar de retirarla, ¿qué ocurriría con la línea y el total del pedido antiguo con `Nullify`? ¿Y con `Cascade`?

### Ampliación opcional

- Impide confirmar un pedido que incluya platos retirados. Identifica las líneas afectadas y permite quitarlas. Comprueba qué vista observa los cambios de `Plato.disponible`.

### Para pensar

Si el restaurante corrige el nombre de un plato, el historial mostrará el nuevo nombre y conservará el precio original. Si necesitáramos una copia exacta del ticket, ¿qué otros datos guardarías en la línea?
