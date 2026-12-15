# 5.2 async/await

## Funciones asíncronas

Una **función asíncrona** es una función que puede quedarse esperando sin bloquear el hilo en el que se ejecuta. Se declara con la palabra clave `async`:

```swift
struct Usuario: Codable, Identifiable {
    let id: Int
    let nombre: String
}

func descargarUsuarios() async throws -> [Usuario] {
    let url = URL(string: "https://ejemplo.com/usuarios.json")!
    //esperamos a que lleguen los datos, sin bloquear el hilo
    let (datos, respuesta) = try await URLSession.shared.data(from: url)
    //un error del servidor (404, 500...) no lanza ningún error: hay que comprobarlo
    guard let http = respuesta as? HTTPURLResponse,
          (200..<300).contains(http.statusCode) else {
        throw URLError(.badServerResponse)
    }
    return try JSONDecoder().decode([Usuario].self, from: datos)
}
```

El método `data(from:)` de `URLSession` es a su vez una función asíncrona: descarga el contenido de una URL. Para llamar a una función asíncrona hay que poner delante `await` (y `try` si además puede lanzar errores, como en este caso). El `await` marca un **posible punto de suspensión**: si la operación tiene que esperar, como aquí la respuesta del servidor, la función se suspende, el hilo queda libre para hacer otras cosas (por ejemplo, seguir dibujando la interfaz) y, cuando llegan los datos, la función continúa desde ese punto. Que pueda suspenderse no quiere decir que lo haga siempre: algunas llamadas terminan sin llegar a esperar.

> `data(from:)` solo lanza un error si falla la comunicación (no hay conexión, el servidor no existe...). Si el servidor responde con un error, por ejemplo un 404 porque la URL no existe, la respuesta llega normalmente y somos nosotros los que tenemos que comprobar el código de estado.

Lo importante es que el código **se lee de arriba abajo**, como si fuera síncrono, aunque entre una línea y la siguiente puedan pasar varios segundos.

> Una función asíncrona solo se puede llamar desde otra función asíncrona (o desde una tarea, como veremos ahora). Es lo mismo que pasa con `throws`: una función que lanza errores solo se puede llamar con `try` desde un sitio que pueda tratarlos.

## Llamar a funciones asíncronas desde SwiftUI

El código de las vistas (el `body`, las acciones de los botones) no es asíncrono. Para llamar desde él a una función asíncrona tenemos dos opciones.

Si queremos que se ejecute **al aparecer la vista**, usamos el modificador `.task`, que es la versión asíncrona de `.onAppear`:

```swift
struct UsuariosView: View {
    @State private var usuarios: [Usuario] = []
    @State private var error = ""

    var body: some View {
        List(usuarios) { usuario in
            Text(usuario.nombre)
        }
        .overlay {
            if !error.isEmpty {
                Text(error)
            }
        }
        .task {
            do {
                usuarios = try await descargarUsuarios()
            } catch {
                self.error = "No se han podido descargar los usuarios"
            }
        }
    }
}
```

Si queremos que se ejecute **al pulsar un botón** (o en respuesta a cualquier otra acción del usuario), creamos una **tarea** con `Task`:

```swift
Button("Recargar") {
    Task {
        do {
            usuarios = try await descargarUsuarios()
        } catch {
            self.error = "No se han podido descargar los usuarios"
        }
    }
}
```

`Task { ... }` pone en marcha el código asíncrono que contiene y la acción del botón termina inmediatamente, sin esperar. Veremos las tareas con más detalle en la siguiente sección.

> Tratad siempre los errores dentro de la tarea. Si escribimos simplemente `Task { usuarios = try await descargarUsuarios() }`, el código compila, pero si se produce un error se queda guardado en la tarea y nadie se entera: la app no hace nada y no vemos ningún mensaje.

## Varias operaciones a la vez

Si hacemos dos `await` seguidos, la segunda operación no empieza hasta que termina la primera:

```swift
let usuarios = try await descargarUsuarios()
let conversaciones = try await descargarConversaciones()
```

Si las dos operaciones son independientes, es más eficiente que avancen a la vez. Para ello se usa `async let`, que pone en marcha la operación sin esperar a que termine. Esperamos después, cuando necesitamos los resultados:

```swift
async let usuarios = descargarUsuarios()
async let conversaciones = descargarConversaciones()
//aquí las dos descargas están en marcha
let (listaUsuarios, listaConversaciones) = try await (usuarios, conversaciones)
```

Las dos operaciones se ejecutan de forma **concurrente**: avanzan a la vez, pero que se ejecuten realmente en paralelo, en dos núcleos distintos, depende del trabajo y de los recursos disponibles. En el caso de dos descargas, lo que ganamos sobre todo es **solapar las esperas**: en lugar de esperar al servidor dos veces seguidas, esperamos las dos respuestas a la vez.

### Un número variable de operaciones: grupos de tareas

`async let` sirve cuando sabemos al escribir el código cuántas operaciones vamos a lanzar. Pero muchas veces no lo sabemos: por ejemplo, si un servidor nos devuelve los usuarios repartidos en varias páginas, cada una en una URL distinta, y queremos descargarlas todas a la vez. Para estos casos están los **grupos de tareas**:

```swift
func descargarPaginas(_ urls: [URL]) async throws -> [Usuario] {
    try await withThrowingTaskGroup(of: [Usuario].self) { grupo in
        //añadimos una tarea por cada URL
        for url in urls {
            grupo.addTask {
                //(por brevedad, aquí no comprobamos el código de estado HTTP)
                let (datos, _) = try await URLSession.shared.data(from: url)
                return try JSONDecoder().decode([Usuario].self, from: datos)
            }
        }
        //recogemos los resultados según van terminando
        var todos: [Usuario] = []
        for try await pagina in grupo {
            todos.append(contentsOf: pagina)
        }
        return todos
    }
}
```

Veamos cómo funciona:

- `withThrowingTaskGroup(of:)` crea un grupo de tareas cuyos resultados son del tipo indicado (aquí, cada tarea devuelve un array de usuarios). La versión `Throwing` es para tareas que pueden lanzar errores; si no lanzan, se usa `withTaskGroup`.
- Con `addTask` añadimos al grupo una tarea hija, que el sistema puede ejecutar de forma concurrente con las demás. El código no espera a su resultado para añadir la siguiente. Las tareas del grupo no heredan el actor de quien crea el grupo, así que su código se ejecuta fuera del hilo principal (aunque desde ellas se puede llamar con `await` a funciones que deban ejecutarse en él).
- Con `for try await ... in grupo` recorremos los resultados **en el orden en que van terminando las tareas**, no en el que las lanzamos. Si el orden importa, cada tarea puede devolver también su posición.
- El grupo no termina hasta que han terminado todas sus tareas. Si una tarea lanza un error, lo recibimos al recoger su resultado en el `for try await`. Si dejamos que el error salga del grupo, como en el ejemplo, el grupo **cancela las tareas que quedan** y espera a que terminen antes de propagarlo. Que una tarea falle no cancela por sí solo a las demás: si capturásemos el error dentro del grupo con un `do`/`catch`, el resto de tareas seguiría adelante. Si se cancela la tarea que contiene el grupo, también se cancelan todas sus tareas.
- Si hubiera que lanzar muchas tareas (miles de URLs, por ejemplo), convendría limitar cuántas hay en marcha a la vez, en lugar de añadirlas todas de golpe.

Como el bucle `for try await` recibe los resultados de uno en uno, es un buen sitio para mostrar el progreso. Si la función está en el `MainActor` (por ejemplo, en una vista marcada con `@MainActor`, como veremos en la sección sobre el hilo principal), las tareas del grupo se ejecutan fuera del hilo principal, pero el bucle que recoge los resultados se ejecuta en él, y puede actualizar la interfaz:

```swift
var completadas = 0
for try await pagina in grupo {
    todos.append(contentsOf: pagina)
    completadas += 1
    progreso = "Descargadas \(completadas) de \(urls.count) páginas"
}
```

!!! warning "`async` no significa "en otro hilo""
    Es muy habitual pensar que marcar una función como `async` hace que se ejecute en segundo plano. No es así: `async` solo significa que la función **puede esperar sin bloquear**. Si dentro de una función asíncrona hacemos un cálculo largo sin ningún `await`, ese cálculo ocupará el hilo en el que se esté ejecutando la función igual que si no fuera asíncrona. En qué hilo se ejecuta cada cosa lo veremos en la sección sobre el hilo principal.
