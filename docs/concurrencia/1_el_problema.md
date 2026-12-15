
# 5.1 El problema de la concurrencia en Swift

## El hilo principal

En una app iOS, todo lo relacionado con la interfaz de usuario ocurre en un único hilo de ejecución, el **hilo principal** (*main thread*). Es el que dibuja la pantalla, responde a los toques del usuario y ejecuta el código de nuestras vistas: el `body`, las acciones de los botones, los `.onAppear`...

La pantalla se redibuja normalmente 60 veces por segundo (hasta 120 en algunos modelos), así que hay unos 16,7 milisegundos para preparar cada fotograma (unos 8,3 a 120 Hz), y ese tiempo no es todo para nuestro código. Si alguna operación mantiene ocupado el hilo principal más tiempo, la app deja de actualizar la interfaz y de responder: los botones no hacen caso, las listas no se desplazan y, si el bloqueo dura varios segundos, el sistema puede llegar a cerrar la aplicación.

Vamos a verlo con un ejemplo. Esta vista cuenta los números primos hasta dos millones con un algoritmo muy poco eficiente, para que tarde unos segundos:

```swift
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

struct PrimosView: View {
    @State private var resultado = ""
    @State private var pulsaciones = 0

    var body: some View {
        VStack(spacing: 20) {
            //un botón para comprobar si la interfaz responde
            Button("Púlsame: \(pulsaciones)") { pulsaciones += 1 }
            Button("Contar primos") {
                let cuenta = contarPrimos(hasta: 2_000_000)
                resultado = "Hay \(cuenta) primos"
            }
            Text(resultado)
        }
    }
}
```

Si lo ejecutas, pulsas "Contar primos" e intentas pulsar después "Púlsame", verás que **la app no responde** hasta que termina el cálculo. La acción del botón se ejecuta en el hilo principal, y mientras está calculando no puede hacer nada más.

> Para comprobar si el hilo principal está bloqueado, lo más fiable es interactuar con la app: pulsar un botón o desplazar una lista. Un `ProgressView` girando no sirve: su animación la hace el sistema, y puede seguir girando aunque el hilo principal esté bloqueado. Si quieres verificarlo con precisión, Xcode tiene una herramienta para medir los bloqueos (Instruments).

## Esperar y calcular

Hay dos tipos de operaciones "lentas", y es importante distinguirlas porque se resuelven de forma distinta:

- Las operaciones en las que **esperamos**: descargar datos de un servidor, leer un archivo grande... El procesador no está haciendo nada, simplemente espera a que lleguen los datos. Bloquear el hilo principal mientras tanto es un desperdicio: podría seguir dibujando la interfaz mientras esperamos.
- Las operaciones en las que **calculamos**: procesar muchos datos, aplicar un filtro a una imagen, contar primos... Aquí el procesador está realmente ocupado, y la única solución es hacer el trabajo en **otro hilo**, dejando libre el principal.

Una misma operación puede combinar las dos cosas: al descargar datos de un servidor primero esperamos a que lleguen y después calculamos al decodificarlos. Y para no bloquear mientras esperamos no basta con cualquier código: hay que usar funciones que sepan esperar sin bloquear (las asíncronas, que veremos enseguida). Una lectura síncrona de un archivo, por ejemplo con `Data(contentsOf:)`, bloquea el hilo mientras lee, la pongamos donde la pongamos.

Swift tiene, desde la versión 5.5, un sistema de concurrencia integrado en el lenguaje que resuelve los dos casos: las funciones asíncronas (`async`/`await`) para las esperas, y una serie de reglas sobre en qué hilo se ejecuta cada cosa para los cálculos. Es lo que veremos en esta sesión.

> En código anterior (y en mucha documentación que encontraréis por internet) veréis otra forma de hacer esto: con colas de GCD (`DispatchQueue.main.async { ... }`, `DispatchQueue.global().async { ... }`) y funciones que reciben como parámetro una clausura a la que llaman cuando terminan (*completion handlers*). El sistema de `async`/`await` sustituye a todo esto con un código mucho más legible y más seguro.
