# 5.3 Tareas


Una **tarea** (`Task`) es una unidad de trabajo asíncrono. Ya hemos visto las dos formas habituales de crearlas desde SwiftUI: con `Task { ... }` y con el modificador `.task`. Todo código asíncrono se ejecuta dentro de alguna tarea.

## Cancelar tareas

Muchas veces nos interesa poder detener una operación larga, por ejemplo si el usuario pulsa un botón "Cancelar" o abandona la pantalla. Para ello, `Task { ... }` devuelve un valor que representa la tarea, y que podemos guardar para cancelarla después:

```swift
struct DescargaView: View {
    @State private var tarea: Task<Void, Never>?

    var body: some View {
        VStack {
            Button("Empezar") {
                //si ya había una tarea en marcha, la cancelamos
                tarea?.cancel()
                tarea = Task {
                    //...operación larga
                }
            }
            Button("Cancelar") {
                tarea?.cancel()
            }
        }
    }
}
```

> `Task<Void, Never>` es el tipo de una tarea que no devuelve ningún resultado (`Void`) y no lanza errores (`Never`).

Fíjate en el `tarea?.cancel()` antes de crear la tarea nueva. Si el usuario pulsa "Empezar" dos veces, sin esa línea perderíamos la referencia a la primera tarea, pero **seguiría ejecutándose**: descartar la referencia a una tarea no la cancela. Otra opción es desactivar el botón mientras hay una tarea en marcha.

Pero cuidado: **la cancelación es cooperativa**. Llamar a `cancel()` no detiene la tarea a la fuerza: solo la marca como cancelada. Es el código de la tarea el que tiene que comprobar de vez en cuando si lo han cancelado, y en ese caso terminar. Para ello tenemos dos opciones:

- Consultar `Task.isCancelled`, que es `true` si la tarea actual está cancelada.
- Llamar a `try Task.checkCancellation()`, que lanza un error (`CancellationError`) si la tarea está cancelada.

```swift
func procesar(_ elementos: [Elemento]) async {
    for elemento in elementos {
        if Task.isCancelled {
            return
        }
        await procesarUno(elemento)
    }
}
```

Algunas funciones asíncronas del sistema reaccionan a la cancelación por sí mismas. Por ejemplo, si cancelamos una tarea mientras está esperando en `Task.sleep` o en `URLSession.shared.data(from:)`, la espera se interrumpe y la función lanza un error. Pero no todas lo hacen, y el error no es siempre el mismo: `Task.sleep` lanza `CancellationError`, pero `URLSession` lanza un `URLError` con el código `.cancelled`. Y una función nuestra no comprueba nada por el hecho de ser `async`: si queremos que reaccione a la cancelación, tenemos que hacerlo nosotros.

Normalmente, si el usuario cancela no queremos mostrarle un mensaje de error. Una forma de conseguirlo es comprobar en el `catch` si la tarea se ha cancelado:

```swift
do {
    let nuevos = try await descargarUsuarios()
    //si nos han cancelado mientras tanto, no mostramos los resultados
    try Task.checkCancellation()
    usuarios = nuevos
} catch {
    if Task.isCancelled {
        return
    }
    self.error = "No se han podido descargar los usuarios"
}
```

> Ten en cuenta que `cancel()` no espera a que la tarea termine: solo la marca. Por eso, antes de mostrar los resultados de una operación, conviene comprobar si la tarea se ha cancelado, como en el ejemplo.

## Tareas automáticas en SwiftUI

Las tareas creadas con el modificador `.task` tienen una ventaja: **SwiftUI las cancela automáticamente cuando la vista desaparece**. Así, si la vista estaba descargando datos y el usuario se va a otra pantalla, la descarga se cancela sin que tengamos que hacer nada. Como siempre, la cancelación es cooperativa: SwiftUI marca la tarea como cancelada, y el código reacciona cuando lo comprueba.

!!! warning "No metas un `Task { ... }` dentro de `.task`"
    `Task { ... }` crea una tarea independiente, que no depende de la tarea en la que se crea: si se cancela la de `.task`, la nueva sigue ejecutándose. Si dentro de `.task` escribimos `Task { ... }`, perdemos precisamente la cancelación automática que queríamos aprovechar. El código de `.task` ya es asíncrono: podemos usar `await` directamente.

La variante `.task(id:)` va más allá: la tarea se vuelve a lanzar cada vez que cambia el valor indicado en `id`, cancelando la anterior si todavía no había terminado. Es lo que usamos en la sesión de consultas para retardar las búsquedas:

```swift
.task(id: textoBusqueda) {
    do {
        try await Task.sleep(for: .milliseconds(500))
        actualizarBusqueda()
    } catch {
        //la espera se ha cancelado porque el texto ha vuelto a cambiar
    }
}
```

Ahora ya podemos entender cómo funciona: `Task.sleep` es una función asíncrona que espera el tiempo indicado sin bloquear el hilo. Si mientras espera cambia el texto, SwiftUI cancela la tarea, y `Task.sleep` reacciona a la cancelación lanzando un error, así que no se llega a llamar a `actualizarBusqueda()`.
