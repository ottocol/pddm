# 5.6 Ejercicios de concurrencia en Swift y en Core Data

Vamos a añadir a la aplicación de notas la posibilidad de **importar notas** desde un servidor. Las notas están en un archivo JSON con 10.000 notas, publicado junto a estos apuntes. Lo usaremos para ver en la práctica la diferencia entre hacer el trabajo en el hilo principal y hacerlo en segundo plano.

El ejercicio tiene dos partes:

- La **primera parte** (descargar las notas) solo usa la concurrencia de Swift. La puedes hacer en cuanto hayas visto las secciones 1 a 4.
- La **segunda parte** (importar las notas en Core Data) necesita además la sección 5, sobre concurrencia en Core Data.

> Antes de empezar, haz un `commit` con el mensaje `terminada no presencial 2`.

Además del código, en la entrega tendrás que responder a algunas preguntas, que se indican en cada apartado. Incluye todas las respuestas en un archivo llamado `respuestas_concurrencia.txt` o `respuestas_concurrencia.md` (si lo quieres hacer en *markdown*) incluido en el proyecto.

## Preparación

**Crea una vista `ImportarView`** con el siguiente esqueleto, y añádela como tercera pestaña del `TabView` de `ContentView`, con el título "Importar" y el icono `square.and.arrow.down`.

```swift
import SwiftUI
import CoreData

//cómo viene cada nota en el JSON
struct NotaJSON: Codable {
    let texto: String
    let fecha: Date
}

@MainActor
struct ImportarView: View {
    @Environment(\.managedObjectContext) private var contexto
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \Libreta.nombre, ascending: true)])
    private var libretas: FetchedResults<Libreta>

    @State private var libretaSeleccionada: Libreta?
    @State private var importando = false
    @State private var mensaje = ""

    //Todas las notas en un solo archivo
    let urlNotas = URL(string: "https://ottocol.github.io/pddm/concurrencia/datos/notas.json")!
    //las mismas notas, repartidas en 5 archivos 
    let urlsPartes = (1...5).map { URL(string: "https://ottocol.github.io/pddm/concurrencia/datos/notas_\($0).json")! }

    var body: some View {
        VStack(spacing: 20) {
            Picker("Importar en la libreta", selection: $libretaSeleccionada) {
                Text("Sin libreta").tag(nil as Libreta?)
                ForEach(libretas) { libreta in
                    Text(libreta.nombre ?? "").tag(libreta as Libreta?)
                }
            }

            Button("Descargar") {
                //apartado "Descargar las notas"
            }

            Button("Descargar en paralelo") {
                //apartado "Descargar en paralelo"
            }

            Button("Importar en el hilo principal") {
                //apartado "Importar en el hilo principal"
            }

            Button("Importar en segundo plano") {
                //apartado "Importar en segundo plano"
            }

            Button("Borrar todas las notas", role: .destructive) {
                //apartado "Borrar todas las notas"
            }

            //reloj que se actualiza 10 veces por segundo desde el hilo principal:
            //si se para, el hilo principal está bloqueado
            TimelineView(.periodic(from: .now, by: 0.1)) { reloj in
                Text(reloj.date, format: .dateTime.minute().second().secondFraction(.fractional(1)))
                    .monospacedDigit()
            }

            //se ve mientras se descarga o se importa
            if importando {
                ProgressView()
            }

            Text(mensaje)
        }
        .padding()
    }
}
```

## Primera parte: descargar las notas (0.3 puntos)

### Descargar las notas 

Escribe en `ImportarView` una función que descargue el JSON de una URL y lo decodifique a un array de `NotaJSON`:

```swift
nonisolated func descargarNotas(de url: URL) async throws -> [NotaJSON] {
    //FALTA el código
}
```

- Las fechas del JSON están en formato ISO 8601. Recuerda configurar el *decoder* para que las decodifique correctamente (lo vimos en la sesión de persistencia básica).
- Comprueba el código de estado HTTP de la respuesta antes de decodificar, como en el ejemplo de la sección de `async`/`await`.
- Fíjate en que la función es `nonisolated`. Decodificar 10.000 notas lleva su tiempo, y así no se hace en el hilo principal.

En la acción del botón "Descargar", llama a la función con la URL `urlNotas` dentro de una tarea, y muestra en `mensaje` cuántas notas se han descargado o, si se produce un error, un mensaje que lo indique. Pon `importando` a `true` antes de descargar y a `false` al terminar para que aparezca el *spinner*.

Comprueba que se descargan 30.000 notas. De momento no es necesario hacer nada con ellas, luego las añadiremos a Core Data. Después cambia provisionalmente la URL por una incorrecta y comprueba que se muestra el error y la app no se cierra.

### Descargar en paralelo 

Las mismas notas están también repartidas en 5 archivos (`urlsPartes`). Vamos a descargarlos todos a la vez.

Escribe una función `descargarEnParalelo() async throws -> [NotaJSON]` que descargue los 5 archivos a la vez con un **grupo de tareas**, reutilizando `descargarNotas(de:)`, y que devuelva todas las notas juntas. Mientras se descargan, `mensaje` debe mostrar el progreso: "Descargados 3 de 5 archivos", por ejemplo.

En la acción del botón "Descargar en paralelo", llama a esta función dentro de una tarea y, al terminar, muestra en `mensaje` cuántas notas se han descargado, igual que en el apartado anterior.

Comprueba que se descargan igualmente todas las notas y que el progreso se ve en pantalla.

### Preguntas sobre rendimiento 

**Mide el tiempo de descarga** con un único archivo (botón "Descargar") y con los 5 en paralelo, y comenta el resultado. No esperes necesariamente una gran diferencia: piensa de qué puede depender. Para medir el tiempo:

```swift
let inicio = Date()
//...lo que queremos medir
let segundos = Date().timeIntervalSince(inicio)
mensaje = "Descargadas en \(segundos.formatted(.number.precision(.fractionLength(1)))) segundos"
```

**Quita provisionalmente el `nonisolated`** de `descargarNotas(de:)`. Ahora la función pertenece al `MainActor`, como el resto de la vista. Antes de probarlo, piensa: ¿se bloqueará la interfaz durante la descarga? Después pruébalo con los dos botones de descarga mientras observas el reloj, y mide cuánto tarda la decodificación. Como es poco tiempo, mídelo en milisegundos y muéstralo en la consola:

```swift
let inicio = Date()
let notas = try decoder.decode([NotaJSON].self, from: datos)
print("Decodificación: \(Int(Date().timeIntervalSince(inicio) * 1000)) ms")
```

Explica lo que has observado: ¿qué parte de la función se ejecuta en el hilo principal y cuál no? ¿Por qué, entonces, conviene que sea nonisolated? Al terminar, vuelve a poner el nonisolated.


## Segunda parte: importar las notas en Core Data


### Preparación

**Activa la depuración de concurrencia de Core Data**: añade el argumento de lanzamiento `-com.apple.CoreData.ConcurrencyDebug 1`, como se explica en la sección de Core Data, y déjalo activado durante todo el ejercicio. Comprueba que al arrancar la app aparece en la consola el mensaje `Core Data multi-threading assertions enabled`.


### Borrar todas las notas (0.1 puntos)

En esta parte vas a importar varias veces 10.000 notas, así que lo primero es poder borrarlas fácilmente. Haz que el botón "Borrar todas las notas" borre todas las notas con un **borrado masivo** en un contexto en segundo plano, como se explica en la sección de Core Data, y muestre en `mensaje` cuántas notas se han borrado.

Comprueba que, tras borrar, la lista de notas queda vacía **sin necesidad de cambiar de pestaña ni reiniciar la app**, y que las libretas siguen existiendo. Si la lista sigue mostrando las notas, repasa en la sección de Core Data qué hay que hacer después de una operación masiva.

> Con este botón no hace falta borrar la app del simulador para volver a empezar.

### Importar en el hilo principal (0.1 puntos)

Escribe una función `importarEnPrincipal(_ notas: [NotaJSON])` que cree en el contexto de la vista (el `viewContext`) una `Nota` por cada nota del array, en la libreta seleccionada en el `Picker`, y al final guarde el contexto.

En la acción del botón "Importar en el hilo principal", dentro de una tarea: descarga las notas (con la función de descarga que prefieras), impórtalas con esta función, y muestra en `mensaje` cuántas notas se han importado y cuánto tiempo ha tardado la importación, sin contar la descarga.

Importa las notas mientras observas el reloj, e intenta cambiar de pestaña mientras se importan. Comprueba en la lista que las notas se han importado.

**Para la entrega:** indica cuánto ha tardado la importación, describe qué le pasa a la interfaz mientras tanto y explica por qué ocurre.

### Importar en segundo plano (0.25 puntos)

Escribe una función `importarEnSegundoPlano(_ notas: [NotaJSON]) async throws` que haga la importación en un contexto en segundo plano, por lotes de 500 notas. Después de cada lote, actualiza `mensaje` para indicar el progreso ("Importadas 1500 de 10000", por ejemplo).

**De momento, importa las notas sin libreta**: lo resolveremos en el siguiente apartado.

En la acción del botón "Importar en segundo plano", descarga las notas con `descargarEnParalelo()` e impórtalas con esta función, midiendo también el tiempo de importación.

Comprueba que:

- El reloj sigue avanzando durante toda la importación, y se puede cambiar de pestaña.
- Si cambias a la pestaña de la lista durante la importación, las notas van apareciendo según se importan.
- La app no se cierra por ningún error de concurrencia de Core Data (recuerda que tienes activada la depuración).

**Para la entrega:** compara el tiempo con el del apartado anterior. Explica también por qué las notas aparecen en la lista sin que hayas escrito ningún código para actualizarla, y por qué en cambio en el borrado masivo sí tuviste que avisar al `viewContext`.

### Importar en la libreta seleccionada (0.15 puntos)

Ahora haz que las notas importadas en segundo plano se guarden en la libreta seleccionada en el `Picker` (o sin libreta, si está seleccionado "Sin libreta").

Primero hazlo de la forma "intuitiva": dentro del `perform`, asigna directamente `libretaSeleccionada` a la libreta de cada nota. Ejecuta la app, selecciona una libreta e importa. Lee el mensaje de error de la consola. Después corrígelo como se explica en la sección de Core Data.

**Para la entrega:** copia el mensaje de error que obtuviste y explica en dos o tres líneas por qué se produce y cómo lo has resuelto.

### Cancelar la importación (0.1 puntos)

Añade un botón "Cancelar" que se vea solo mientras se está importando, y que cancele la importación en segundo plano.

- Guarda la tarea de la importación en segundo plano en una variable de estado, para poder cancelarla.
- La función `importarEnSegundoPlano` debe comprobar entre lote y lote si se ha cancelado la tarea y, en ese caso, terminar sin importar más notas.
- Al cancelar, `mensaje` debe indicar cuántas notas se habían importado, y no un mensaje de error. Ten en cuenta que, si se cancela durante la descarga, `URLSession` lanza un error (como se explica en la sección de tareas).

Comprueba que:

- Si pulsas "Cancelar" a mitad de la importación, se detiene y el indicador de actividad desaparece.
- Si pulsas "Cancelar" mientras todavía se están descargando los archivos, también se cancela la descarga.

**Para la entrega:**

- Explica por qué se cancela la descarga en paralelo sin que hayas escrito ningún código específico para ello.
- Las notas importadas antes de cancelar se quedan en la base de datos. ¿Te parece un comportamiento correcto? Si quisieras que la importación fuera "todo o nada" (o se importan todas las notas o ninguna), ¿cómo lo harías? No hace falta que lo implementes.

### Opcional: importación masiva (sin puntuación)

Si te sobra tiempo, añade un botón "Importación masiva" que importe las notas con un `NSBatchInsertRequest`, avisando al `viewContext` de los objetos insertados, y mide el tiempo.

**Para la entrega:** compara el tiempo con el de la importación por lotes. ¿Por qué con esta técnica no podrías guardar las notas en la libreta seleccionada? ¿En qué casos usarías cada una?
