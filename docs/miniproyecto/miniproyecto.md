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

> Si quieres que la *preview* de Xcode muestre datos de prueba en esta pantalla cuando implementes el listado, ve al archivo `Persistence` y descomenta el código que está comentado, y que crea datos de prueba para esta y otras pantallas.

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

**En la carpeta `Modelo` queda lógica de negocio de los pedidos por implementar** (`Pedido+Extras`). En la plantilla tienes ya algunos métodos implementados para que no gastes tanto tiempo, **los que tienes que implementar tienen un `//TODO:`**.

Algunos detalles:

- Ninguna de estas funciones guarda el contexto de persistencia. Lo tendrán que guardar quien las llame.
- Si necesitas el contexto de persistencia en alguna función y no te lo pasan como parámetro puedes usar `managedObjectContext`, que se define en la clase base.
- Las consultas que use una `@FetchRequest` deben tener `sortDescriptors`, aunque solo vayan a devolver un objeto. Si no, la app fallará al mostrar la vista.
- Para ordenar las líneas por el nombre de su plato en una consulta, puedes usar `NSSortDescriptor(key: "plato.nombre", ascending: true)`.

### Añadir un plato al pedido

En `CartaView`, la acción del botón "Añadir" de momento solo devolvía `true`. Implementa ahora código que **añada el plato al pedido actual y guarde el contexto**:

1. Obtén el pedido actual con la función `actual` que has implementado en `Pedido+Extras`. Recuerda que si todavía no había pedido, lo creaba, es lo que necesitamos aquí. Tendrás que capturar los posibles errores.
2. Añade el plato al pedido actual con el método `añadir` de  `Pedido+Extras`
3. Guarda el contexto de persistencia con  `contexto.guardar()` (este método está implementado en `NSManagedObjectContext+Guardar`). También puedes hacerlo con `save()` pero `guardar()` trata los errores y ahorra cierto trabajo.
4. La clausura debe devolver `true` solo si se haya guardado la unidad correctamente.

### Contador del carrito en la pestaña de pedido

En `Pedido+Extras` deberías tener implementados ya `actualRequest` y `numPlatos`. Descomenta el código  de la función `actualizarContador()` en `ContentView.swift`. Cada vez que añades un plato al pedido, en el carrito de la pestaña «Tu pedido» debe incrementarse el número aunque de momento no se verá reflejado en la propia pantalla de pedido.

### El formulario del pedido, paso a paso

> Nota: esta es probablemente la parte más compleja de la *app*, por eso vamos a hacerla muy poco a poco.

En «Tu pedido» queremos ver el pedido que estamos preparando. Si todavía no hemos añadido ningún plato, veremos la vista de pedido vacío (llamada `pedidoVacio`).

**Punto de partida.** En `PedidoActualView`, utiliza `Pedido.actualRequest` que definiste en `Pedido+Extras` para consultar el pedido en curso. En la línea 6 sustituye el `//TODO` por un `@FetchRequest`. Aquí tienes el código. Fijate que aunque la consulta devuelve un array en realidad actual solo puede haber uno.

```swift
@FetchRequest(fetchRequest: Pedido.actualRequest, animation: .default)
private var pedidos: FetchedResults<Pedido>
```

Dentro del `Group`, si la consulta devuelve algún pedido, muestra `FormularioPedido()` sin pasarle nada todavía. En caso contrario muestra `pedidoVacio`. 

Comprueba que, al añadir el primer plato desde la carta, la pestaña «Tu pedido» pasa de estar vacía a mostrar el formulario de ejemplo. A partir de aquí podrás probar cada cambio por separado.

!!! tip "Cómo probar el formulario"
    La preview de `FormularioPedido` muestra la vista padre, que se ocupa de crear el formulario. Así podrás cambiar los parámetros del formulario sin retocar la preview. Si el contexto de la preview está vacío, verás «Tu pedido está vacío». Para probar con los platos que añadas desde la carta, ejecuta la app en el simulador.

#### 1. Pasar el pedido y mostrar su total

Declara en `FormularioPedido` una propiedad `let pedido: Pedido`. En la propiedad calculada `total`, sustituye el cero provisional por el total del pedido.

En `PedidoActualView`, pásale al formulario de pedido el pedido actual, el compilador se estará "quejando" porque no se lo pasas:

```swift
FormularioPedido(pedido: pedido)
```

**Comprueba** que el total corresponde a los platos que has añadido aunque la fila siga mostrando «Plato de ejemplo». 

!!! warning "El total todavía no funcionará bien del todo"
Tras ejecutar la app, si añades platos y vas a la pestaña de pedido el total debería actualizarse bien. Pero si vuelves a la carta y añades más, el pedido seguirá mostrando el total anterior. Esto es normal en el punto en el que nos encontramos. Aunque los datos se han actualizado en Core Data, SwiftUI no vuelve a evaluar el `body` de `FormularioPedido` una vez pintado y no lo repinta. Si detienes la aplicación y vuelves a ejecutarla, deberías comprobar que el total es correcto. Resolveremos este problema en el paso 4.

#### 2. Mostrar los platos a través de la relación

Ya tienes el pedido. ¿Cómo puedes llegar desde él a sus líneas?

En la sección «Platos», coloca la `FilaLinea` de ejemplo dentro de un `ForEach` que recorra `pedido.lineasOrdenadas`. Sustituye el nombre y la cantidad de ejemplo por los valores de cada línea. La fila espera un `Int` y la cantidad está almacenada como `Int16`. Conserva tanto el `print` como el modificador `.swipeActions` de cada fila.

**Comprueba** que dos unidades del mismo plato aparecen en una sola fila. Pulsa «+» y observa la consola. De momento simplemente se imprime el número de unidades pero no se guarda.

De momento, con las filas de pedido pasará lo mismo que pasa con el total, la primera vez que añadas y lo muestres lo verás actualizado pero si vuelves a añadir desde la carta ya no se actualizará hasta que pares y vuelvas a poner en marcha la app.

#### 3. Guardar un cambio de cantidad

En la clausura de `FilaLinea`, sustituye el `print` por código que asigne la nueva cantidad a la línea y guarde el contexto con `contexto.guardar()`. Convierte el valor a `Int16`. 

De momento solo se incrementará o decrementará en 1, es el mismo problema que veníamos teniendo con el total y lo intentaremos solucionar en el siguiente paso. (Explicación, por si quieres saberla: el Stepper calcula la nueva cantidad a partir del valor que recibe la fila. Como todavía no estamos observando los cambios de las líneas de pedido, la fila sigue recibiendo el valor original, aunque hayamos modificado y guardado la cantidad en Core Data.)

#### 4. Conseguir que el formulario observe las líneas

La propiedad `pedido.lineasOrdenadas`, que utiliza la relación `lineasPedido`, nos ha permitido obtener las líneas. Al pasar de dos entrecots a tres, ¿ha cambiado el conjunto de líneas que pertenecen al pedido? Sigue siendo el mismo. Lo que ha cambiado es la propiedad `cantidad` de una de ellas.

Queremos que el formulario se actualice al modificarse una línea y vuelva a calcular el total. Para ello utilizaremos una consulta de `LineaPedido` que observe las líneas del pedido que estamos mostrando.

1. Declara en `FormularioPedido`: `@FetchRequest private var lineas: FetchedResults<LineaPedido>`.
2. Al declarar lo anterior, hace falta inicializarlo, te servirá el siguiente inicializador

```swift
init(pedido: Pedido) {
    self.pedido = pedido

    let consulta = LineaPedido.request(de: pedido)
    _lineas = FetchRequest(fetchRequest: consulta,
                          animation: .default)
}
```

Fíjate en que aquí intervienen tres tipos diferentes, con nombres bastante parecidos:


| Expresión | Tipo | Qué representa |
|---|---|---|
| `consulta` | `NSFetchRequest<LineaPedido>` | La consulta de Core Data, con su predicado y sus criterios de ordenación |
| `_lineas` | `FetchRequest<LineaPedido>` | El *property wrapper* de SwiftUI que se encarga de ejecutar la consulta y mantener actualizados los resultados |
| `lineas` | `FetchedResults<LineaPedido>` | Los resultados de la consulta que utilizaremos en el `ForEach` |

El guion bajo nos permite acceder al propio property wrapper para inicializarlo. Una vez inicializado, en el resto del código utilizaremos lineas, sin guion bajo.

El parámetro animation: .default es opcional y permite que SwiftUI anime los cambios en la lista, por ejemplo cuando eliminamos un plato.

3. En el `ForEach`, sustituye `pedido.lineasOrdenadas` por `lineas`. Conserva el código de cada fila y sigue obteniendo el total de `pedido.total`.

**Comprueba** que al pulsar «+» y «−» se actualizan la cantidad y el total sin salir de la pestaña.

!!! info "¿Por qué hay dos consultas?"
    La vista padre observa los pedidos para saber cuándo debe aparecer o desaparecer el formulario. El formulario observa las líneas para saber cuándo debe actualizar las cantidades y el total. Al confirmar un pedido cambia su fecha. Al aumentar una cantidad cambia una línea.

#### 5. Quitar un plato del pedido

El usuario puede pulsar «−» cuando queda una sola unidad o deslizar la fila hacia la izquierda y pulsar «Eliminar» para quitar todas las unidades de golpe. Ambas acciones deben llamar al mismo método del formulario.

- Descomenta `eliminarLinea(_:)`. Llama a `pedido.eliminar(linea)` y guarda el contexto. Comprueba que has implementado en la extensión de `Pedido` la regla de la última línea. Si es la única, se elimina el pedido y la regla `Cascade` se encarga de la línea. Si quedan otras, elimina únicamente la seleccionada.
- Cuando el `Stepper` proponga cero, llama a `eliminarLinea(_:)` en lugar de guardar una línea con cantidad cero.
- Llama también a ese método desde el botón «Eliminar» de `.swipeActions`.

**Comprueba** que puedes quitar un plato con varias unidades de un solo gesto. Quita el último con «−». Debe aparecer la vista de pedido vacío y los platos deben seguir en la carta.

#### 6. Realizar y cancelar el pedido

Completa los dos métodos de los botones del formulario. Deja los mensajes para el siguiente paso.

- En `realizarPedido()`, llama a `pedido.realizar(direccion:telefono:)` con los datos escritos en los campos y guarda el contexto. ¿Por qué deja de devolver este pedido la consulta de la vista padre?
- En `cancelarPedido()`, elimina el pedido del contexto y guarda. Comprueba que se han borrado también sus líneas.

**Comprueba** que las dos acciones hacen desaparecer el formulario. Crea otro pedido y verifica que los campos de entrega empiezan vacíos. Tanto si confirmas como si cancelas, hasta ahora ves exactamente la misma pantalla. ¿Cómo podríamos indicarle al usuario qué acaba de ocurrir?

#### 7. Mostrar la confirmación con `@Binding`

Cuando termina la operación, el formulario desaparece. Si guardáramos la confirmación en un `@State` del propio formulario, ¿qué vista quedaría para mostrarla?

La vista que sigue en pantalla es `PedidoActualView`. Por eso ya tiene un `@State private var mensaje = ""` que utiliza en `pedidoVacio`. El problema es que los botones que deben cambiar ese mensaje están en la vista hija.

!!! note "Una variable de estado, dos vistas"
    Ya has utilizado un *binding* al escribir `TextField("Dirección", text: $direccion)`. El campo de texto puede modificar la dirección que pertenece al formulario. Ahora vas a construir tú una vista que recibe un *binding*.

    En este ejemplo, `Padre` conserva el volumen y `ControlVolumen` puede modificarlo.

    ```swift
    struct Padre: View {
        @State private var volumen = 5

        var body: some View {
            VStack {
                Text("Volumen: \(volumen)")
                ControlVolumen(volumen: $volumen)
            }
        }
    }

    struct ControlVolumen: View {
        @Binding var volumen: Int

        var body: some View {
            Button("Subir") {
                volumen += 1
            }
        }
    }
    ```

    Si escribes tú el inicializador de `ControlVolumen`, recibe la conexión con la variable del padre. El guion bajo permite inicializar el propio *binding*, igual que antes inicializaste la consulta con `_lineas`.

    ```swift
    init(volumen: Binding<Int>) {
        _volumen = volumen
    }
    ```

Aplica el ejemplo al mensaje de confirmación.

1. Declara `@Binding var mensaje: String` en `FormularioPedido`. Mantén el `@State` de la vista padre.
2. Añade el parámetro `mensaje: Binding<String>` al inicializador del paso 4 y asigna `_mensaje = mensaje`. Conserva las inicializaciones de `pedido` y `_lineas`.
3. En la vista padre, crea el formulario con `FormularioPedido(pedido: pedido, mensaje: $mensaje)`.
4. Utiliza el resultado de la llamada a `contexto.guardar()` que ya tienes en cada operación. Solo si devuelve `true`, asigna «¡Tu pedido está en camino!» al realizar el pedido, «Pedido cancelado» al cancelarlo o una cadena vacía al eliminar una línea. Así evitarás que reaparezca una confirmación antigua.

**Prueba final.** Confirma un pedido, cancela otro y vacía un tercero quitando la última línea. Debes ver sucesivamente el mensaje de envío, el de cancelación y la invitación a añadir platos desde la carta.

## Historial (0,20 puntos)

En `HistorialView` declara la consulta con `Pedido.realizadosRequest`. Activa el bloque de la lista, elimina la fila provisional y completa los textos de fecha, número total de unidades e importe. La navegación ya está preparada.

En `DetallePedidoView` quita el comentario exterior. Sustituye el array vacío del `ForEach` por las líneas ordenadas del pedido. Muestra cantidad, nombre e importe de cada línea. Aprovecha el formato `.formatted(.currency(code: "EUR"))`. La pantalla ya indica si el plato se ha retirado.

## Cuestiones sobre el proyecto (0,15 puntos)

Responde brevemente a estas preguntas en un archivo `PREGUNTAS.TXT` que debes entregar junto con el proyecto

1. ¿Qué línea de `Persistence.swift` permite que la interfaz incorpore los cambios de un contexto en segundo plano? ¿Qué esperarías ver en SQLite y en pantalla si la desactivaras?
2. ¿Por qué guardamos la versión después de guardar los platos? ¿Qué podría ocurrir si fallase el guardado y ya hubiéramos cambiado la preferencia?
3. Si borráramos la hamburguesa en lugar de retirarla, ¿qué ocurriría con la línea y el total del pedido antiguo con `Nullify`? ¿Y con `Cascade`?
4. Si el restaurante corrige el nombre de un plato, el historial mostrará el nuevo nombre y conservará el precio original. Si necesitáramos una copia exacta del ticket, ¿qué otros datos guardarías en la línea?
