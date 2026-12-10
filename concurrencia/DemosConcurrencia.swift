//  Demos de la sesión de concurrencia en Swift
//  Xcode 15 / Swift 5.9 / iOS 17
//
//  Para usarlas: crear un proyecto iOS App (SwiftUI, Storage: None), añadir este archivo
//  y poner DemosView() en lugar de ContentView() en el archivo de la app.

import SwiftUI

struct DemosView: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink("1. UI bloqueada") { DemoBloqueo() }
                NavigationLink("2. async/await") { DemoAsync() }
                NavigationLink("3. Secuencial vs paralelo") { DemoParalelo() }
                NavigationLink("4. Task group") { DemoTaskGroup() }
                NavigationLink("5. Cancelación") { DemoCancelacion() }
                NavigationLink("6. Data race y actores") { DemoActores() }
            }
            .navigationTitle("Concurrencia")
        }
    }
}

#Preview {
    DemosView()
}

// MARK: - Funciones auxiliares

//simula una operación lenta (una descarga, un cálculo...) sin bloquear el hilo
func operacionLenta(_ nombre: String, segundos: Double) async throws -> String {
    try await Task.sleep(for: .seconds(segundos))
    return "\(nombre) (\(segundos) s)"
}

func segundosDesde(_ inicio: Date) -> String {
    String(format: "%.1f", Date().timeIntervalSince(inicio))
}

//cuenta los primos hasta "limite" con un algoritmo muy poco eficiente, para que tarde
//unos segundos. Es una función global síncrona: se ejecuta en el hilo de quien la llama
func contarPrimos(hasta limite: Int) -> Int {
    var cuenta = 0
    for n in 2...limite {
        var esPrimo = true
        var divisor = 2
        while divisor * divisor <= n {
            if n % divisor == 0 {
                esPrimo = false
                break
            }
            divisor += 1
        }
        if esPrimo {
            cuenta += 1
        }
    }
    return cuenta
}

// MARK: - Demo 1: UI bloqueada

//En Xcode 15 el protocolo View solo aísla al MainActor el "body" de la vista.
//Marcamos la vista entera con @MainActor para que sus métodos también lo estén,
//sin depender de otras reglas (desde Xcode 16 esto ya no hace falta).
@MainActor
struct DemoBloqueo: View {
    @State private var pulsaciones = 0
    @State private var estado = ""

    var body: some View {
        VStack(spacing: 20) {
            Text("Pulsaciones: \(pulsaciones)")
            Button("Púlsame") { pulsaciones += 1 }

            Button("Tarea lenta (bloqueante)") {
                estado = "Trabajando..."
                //bloquea el hilo principal 3 segundos: la UI se congela
                //y el texto "Trabajando..." ni siquiera llega a verse
                Thread.sleep(forTimeInterval: 3)
                estado = "Terminado (bloqueante)"
            }

            Button("Tarea lenta (async)") {
                estado = "Trabajando..."
                Task {
                    //suspende la tarea, pero el hilo principal queda libre
                    try? await Task.sleep(for: .seconds(3))
                    estado = "Terminado (async)"
                }
            }

            Button("Cálculo en un Task") {
                estado = "Calculando..."
                Task {
                    //la tarea hereda el MainActor y contarPrimos no tiene ningún await:
                    //el cálculo ocupa el hilo principal y la UI se congela
                    let cuenta = contarPrimos(hasta: 2_000_000)
                    estado = "\(cuenta) primos (Task)"
                }
            }

            Button("Cálculo nonisolated") {
                estado = "Calculando..."
                Task {
                    //contarFuera es nonisolated y async: se ejecuta fuera del hilo principal,
                    //y mientras tanto la tarea espera sin bloquearlo
                    let cuenta = await contarFuera(hasta: 2_000_000)
                    //de vuelta en el MainActor
                    estado = "\(cuenta) primos (nonisolated)"
                }
            }

            Text(estado)
        }
        .buttonStyle(.bordered)
    }

    //no aislada y async: en Swift 5.9 se ejecuta en el pool de hilos
    nonisolated func contarFuera(hasta limite: Int) async -> Int {
        contarPrimos(hasta: limite)
    }
}

// MARK: - Demo 2: async/await y errores

struct ErrorDescarga: LocalizedError {
    var errorDescription: String? { "No se ha podido descargar el perfil" }
}

//falla la mitad de las veces, para ver el tratamiento de errores
func descargarPerfil() async throws -> String {
    try await Task.sleep(for: .seconds(2))
    if Bool.random() {
        throw ErrorDescarga()
    }
    return "Perfil de pepe"
}

@MainActor
struct DemoAsync: View {
    @State private var resultado = "Pulsa para descargar"
    @State private var cargando = false

    var body: some View {
        VStack(spacing: 20) {
            if cargando {
                ProgressView()
            }
            Text(resultado)
            Button("Descargar") {
                //desde código síncrono (la acción del botón) creamos una tarea
                Task {
                    await descargar()
                }
            }
            .buttonStyle(.bordered)
            .disabled(cargando)
        }
    }

    func descargar() async {
        cargando = true
        do {
            resultado = try await descargarPerfil()
        } catch {
            resultado = "Error: \(error.localizedDescription)"
        }
        cargando = false
    }
}

// MARK: - Demo 3: secuencial vs paralelo (async let)

@MainActor
struct DemoParalelo: View {
    @State private var salida = ""

    var body: some View {
        VStack(spacing: 20) {
            Button("Secuencial") { Task { await secuencial() } }
            Button("Paralelo (async let)") { Task { await paralelo() } }
            Text(salida)
                .font(.system(.body, design: .monospaced))
        }
        .buttonStyle(.bordered)
    }

    //cada await espera a que termine la operación anterior: 1 + 2 + 3 = 6 s
    func secuencial() async {
        salida = "Descargando..."
        let inicio = Date()
        do {
            let perfil = try await operacionLenta("perfil", segundos: 1)
            let amigos = try await operacionLenta("amigos", segundos: 2)
            let fotos = try await operacionLenta("fotos", segundos: 3)
            salida = "\(perfil)\n\(amigos)\n\(fotos)\nTotal: \(segundosDesde(inicio)) s"
        } catch {
            salida = "Error: \(error.localizedDescription)"
        }
    }

    //las tres operaciones empiezan a la vez: el total es el de la más lenta, 3 s
    func paralelo() async {
        salida = "Descargando..."
        let inicio = Date()
        async let perfil = operacionLenta("perfil", segundos: 1)
        async let amigos = operacionLenta("amigos", segundos: 2)
        async let fotos = operacionLenta("fotos", segundos: 3)
        do {
            let resultados = try await [perfil, amigos, fotos]
            salida = resultados.joined(separator: "\n") + "\nTotal: \(segundosDesde(inicio)) s"
        } catch {
            salida = "Error: \(error.localizedDescription)"
        }
    }
}

// MARK: - Demo 4: task group

@MainActor
struct DemoTaskGroup: View {
    @State private var completadas: [String] = []

    var body: some View {
        VStack {
            Button("Descargar 5 fotos") {
                Task { await descargarFotos() }
            }
            .buttonStyle(.bordered)
            //las fotos aparecen en el orden en que terminan, no en el que empezaron
            List(completadas, id: \.self) { foto in
                Text(foto)
            }
        }
    }

    func descargarFotos() async {
        completadas = []
        await withTaskGroup(of: String.self) { grupo in
            //una tarea hija por foto; el número de tareas podría ser variable
            for i in 1...5 {
                grupo.addTask {
                    let segundos = Double.random(in: 0.5...3).rounded()
                    return (try? await operacionLenta("foto \(i)", segundos: segundos))
                        ?? "foto \(i): error"
                }
            }
            //recogemos los resultados a medida que van terminando
            for await foto in grupo {
                completadas.append(foto)
            }
        }
    }
}

// MARK: - Demo 5: cancelación

@MainActor
struct DemoCancelacion: View {
    @State private var progreso = 0
    @State private var estado = ""
    @State private var tarea: Task<Void, Never>?
    @State private var segundosEnPantalla = 0

    var body: some View {
        VStack(spacing: 20) {
            ProgressView(value: Double(progreso), total: 10)
            Text(estado)
            HStack {
                Button("Empezar") { empezar() }
                Button("Cancelar") { tarea?.cancel() }
            }
            .buttonStyle(.bordered)

            Divider()

            Text("Llevas \(segundosEnPantalla) s en esta pantalla")
            Text("(vuelve atrás y mira la consola)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        //.task se ejecuta al aparecer la vista y se cancela sola al desaparecer
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                segundosEnPantalla += 1
            }
            print("La tarea de .task se ha cancelado al salir de la pantalla")
        }
    }

    func empezar() {
        tarea?.cancel()
        tarea = Task {
            estado = "Trabajando..."
            progreso = 0
            do {
                for i in 1...10 {
                    //si la tarea se cancela, Task.sleep lanza CancellationError
                    try await Task.sleep(for: .seconds(0.5))
                    progreso = i
                }
                estado = "Terminado"
            } catch {
                estado = "Cancelado en el paso \(progreso)"
            }
        }
    }
}

// MARK: - Demo 6: data race y actores

//una clase normal: varias tareas pueden modificar "valor" a la vez
class ContadorInseguro {
    var valor = 0
    func incrementar() { valor += 1 }
}

//un actor: solo una tarea a la vez puede acceder a su estado
actor ContadorSeguro {
    var valor = 0
    func incrementar() { valor += 1 }
}

@MainActor
struct DemoActores: View {
    @State private var salida = ""

    var body: some View {
        VStack(spacing: 20) {
            Button("Clase (data race)") { Task { await probarClase() } }
            Button("Actor") { Task { await probarActor() } }
            Text(salida)
        }
        .buttonStyle(.bordered)
    }

    //10.000 tareas incrementan el contador a la vez.
    //Normalmente el resultado será MENOR que 10.000: se pierden incrementos.
    //Con "Strict Concurrency Checking = Complete" el compilador avisa del problema.
    func probarClase() async {
        let contador = ContadorInseguro()
        await withTaskGroup(of: Void.self) { grupo in
            for _ in 1...10_000 {
                grupo.addTask {
                    contador.incrementar()
                }
            }
        }
        salida = "Clase: \(contador.valor) (esperado 10000)"
    }

    //con el actor el resultado es siempre 10.000
    func probarActor() async {
        let contador = ContadorSeguro()
        await withTaskGroup(of: Void.self) { grupo in
            for _ in 1...10_000 {
                grupo.addTask {
                    //desde fuera del actor, hay que usar await
                    await contador.incrementar()
                }
            }
        }
        let valor = await contador.valor
        salida = "Actor: \(valor) (esperado 10000)"
    }
}
