# 5.4 El hilo principal

Hemos visto que las funciones asíncronas pueden esperar sin bloquear, pero no hemos dicho **en qué hilo** se ejecutan. Es lo que vamos a ver ahora, y es lo que nos permitirá hacer cálculos largos sin bloquear la interfaz.

## Actores

Cuando varias tareas se ejecutan a la vez en distintos hilos, aparece un problema clásico de la programación concurrente: si dos de ellas modifican la misma variable al mismo tiempo, el resultado puede ser incorrecto, o incluso hacer que la app se cierre. Es lo que se llama una ***data race***.

Swift resuelve esto con los **actores**. Un actor es como una clase, pero que protege su estado haciendo que los accesos a él se ejecuten **de uno en uno**: aunque varias tareas lo llamen a la vez, nunca hay dos trozos de su código ejecutándose al mismo tiempo. Así, sus propiedades nunca se modifican desde dos sitios a la vez.

```swift
actor Contador {
    var valor = 0

    func incrementar() {
        valor += 1
    }
}
```

Como una llamada puede tener que esperar su turno, desde fuera del actor hay que usar `await` para llamar a sus métodos: `await contador.incrementar()`.

> Los actores no garantizan que las llamadas se atiendan en el orden en que llegan, ni tienen un hilo propio: el sistema decide en qué hilo se ejecuta cada trozo de su código.

### Cuidado con los `await` dentro de un actor

El "de uno en uno" tiene un matiz importante. Un método sin ningún `await`, como `incrementar()`, se ejecuta de principio a fin sin que se intercale nada. Pero si un método del actor llega a un `await` y se suspende, **el actor puede atender otras llamadas mientras tanto**, y cuando el método continúa, sus propiedades pueden haber cambiado. A esto se le llama **reentrada**.

```swift
actor Cuenta {
    var saldo = 100

    func retirar(_ cantidad: Int) async throws {
        guard saldo >= cantidad else { throw ErrorPago.saldoInsuficiente }
        //mientras se autoriza el pago, el actor puede atender otra llamada
        try await autorizarPago(cantidad)
        saldo -= cantidad    //¡quizá ya no haya saldo suficiente!
    }
}
```

Con un saldo de 100, dos retiradas de 80 a la vez pueden pasar las dos la comprobación del saldo, suspenderse ambas al autorizar el pago y restar después las dos cantidades, dejando el saldo en -60. No hay una *data race* (nunca se accede a `saldo` desde dos sitios a la vez), pero sí un error de lógica. La solución es comprobar el saldo después del `await`, justo antes de restarlo y sin ningún otro `await` entre las dos operaciones.

## El `MainActor`

El caso más importante de actor es el **`MainActor`**, que representa el hilo principal. Todo el código "aislado" en el `MainActor` se ejecuta en el hilo principal. Para indicar que una función, una clase o una estructura debe ejecutarse en el hilo principal se marca con `@MainActor`:

```swift
@MainActor
func actualizarInterfaz() {
    //esto siempre se ejecutará en el hilo principal
}
```

**Todo lo que modifica la interfaz debe ejecutarse en el `MainActor`.** Las variables `@State` son una excepción: según la documentación de Apple, se pueden modificar de forma segura desde cualquier hilo. Con las clases `@Observable` hay que tener más cuidado: si modificamos sus propiedades desde otro hilo Xcode no muestra ningún aviso, pero SwiftUI espera que los cambios se hagan en el hilo principal y la interfaz podría no actualizarse bien. Por eso Apple recomienda marcar con `@MainActor` las clases `@Observable` que usamos como modelo de las vistas. En general, lo más sencillo es que todo el código de la vista se ejecute en el `MainActor`.

!!! warning "Particularidad de Xcode 15: marca las vistas con `@MainActor`"
    En SwiftUI, el `body` de las vistas está marcado con `@MainActor`, y por tanto también el código de las acciones de los botones y las tareas creadas dentro de él. Pero en Xcode 15 el protocolo `View` **no marca así el resto de métodos de una vista**. Si escribimos en la vista un método `async` y lo llamamos desde una tarea, ese método puede ejecutarse fuera del hilo principal. Con las variables `@State` no pasaría nada, pero sí con cualquier otra cosa que toque la interfaz, y además es fácil perder la pista de en qué hilo se ejecuta cada parte del código.

    Que se ejecute o no en el hilo principal depende de otras reglas que no vamos a ver: por ejemplo, en Swift 5, si la vista usa `@StateObject` u `@ObservedObject`, toda la estructura queda marcada con `@MainActor` sin que lo escribamos. Precisamente para no depender de esas reglas, lo mejor es indicarlo explícitamente.

    Para evitar sorpresas, en este curso marcaremos con `@MainActor` las vistas que tengan métodos asíncronos:

    ```swift
    @MainActor
    struct MiVista: View {
        //...
    }
    ```

    A partir de Xcode 16, el protocolo `View` ya está marcado con `@MainActor` y esto no es necesario. Es un cambio del SDK de iOS que viene con Xcode 16, y se aplica aunque compilemos en modo Swift 5: no tiene que ver con Swift 6.

## Hacer cálculos fuera del hilo principal

¿En qué hilo se ejecuta entonces el código asíncrono? La regla, en Swift 5.9/5.10 (Xcode 15), es:

- Una función o tarea **aislada en un actor** se ejecuta en ese actor. En particular, si está aislada en el `MainActor`, en el hilo principal.
- Una tarea creada con `Task { ... }` hereda el actor del código en el que está escrita (no del hilo en el que se esté ejecutando en ese momento). Una tarea escrita en la acción de un botón, dentro del `body`, se ejecuta, por tanto, en el `MainActor`.
- Una función asíncrona **no aislada** (que no pertenece a ningún actor) se ejecuta en un conjunto de hilos que el sistema gestiona para la concurrencia, **fuera del hilo principal**.

Volvamos al ejemplo de los números primos. Un intento habitual de arreglarlo es meter el cálculo en una tarea:

```swift
Button("Contar primos") {
    Task {
        let cuenta = contarPrimos(hasta: 2_000_000)   //¡sigue bloqueando!
        resultado = "Hay \(cuenta) primos"
    }
}
```

Pero **la interfaz se sigue bloqueando**: la tarea hereda el `MainActor` del botón, y `contarPrimos` es una función síncrona que no tiene ningún punto de suspensión, así que el cálculo ocupa el hilo principal igual que antes.

La solución es hacer el cálculo en una función asíncrona no aislada. Si la escribimos dentro de una vista marcada con `@MainActor`, hay que indicar que no queremos que esté aislada con `nonisolated`:

```swift
@MainActor
struct PrimosView: View {
    @State private var resultado = ""
    @State private var pulsaciones = 0

    var body: some View {
        VStack(spacing: 20) {
            //si el hilo principal está ocupado, este botón no responde
            Button("Púlsame: \(pulsaciones)") { pulsaciones += 1 }
            Button("Contar primos") {
                Task {
                    let cuenta = await contarPrimosEnSegundoPlano(hasta: 2_000_000)
                    resultado = "Hay \(cuenta) primos"
                }
            }
            Text(resultado)
        }
    }

    //no aislada: se ejecuta fuera del hilo principal
    nonisolated func contarPrimosEnSegundoPlano(hasta limite: Int) async -> Int {
        return contarPrimos(hasta: limite)
    }
}
```

Ahora el botón "Púlsame" sigue respondiendo mientras se calcula. Fíjate en lo que ocurre:

1. La tarea se ejecuta en el hilo principal. Al llegar al `await`, llama a `contarPrimosEnSegundoPlano`, que al no estar aislada se ejecuta en otro hilo. Dentro de ella, `contarPrimos`, que es una función síncrona normal, se ejecuta en el mismo hilo que la llama, es decir, también fuera del hilo principal. Mientras tanto, el hilo principal queda libre.
2. Cuando el cálculo termina, la tarea continúa en el hilo principal, ya que pertenece al `MainActor`, y puede modificar `resultado` sin problemas.

Es decir: al llamar a una función asíncrona y al volver de ella, Swift respeta el actor al que pertenece cada código. Si una función del `MainActor` se suspende, al continuar vuelve al `MainActor`. Nosotros solo tenemos que indicar qué código debe ejecutarse dónde.

> Un `await` no implica por sí mismo un cambio de hilo. Lo que decide dónde se ejecuta cada cosa es el aislamiento: aquí cambiamos de hilo porque pasamos de código del `MainActor` a código no aislado, y después volvemos.

> Lo explicado aquí es el comportamiento de Swift 5.9/5.10 (Xcode 15), que es el que usamos en el curso. En las versiones más recientes de Swift (6.2 y posteriores), las reglas sobre dónde se ejecuta el código asíncrono no aislado pueden cambiar según las opciones de concurrencia del proyecto y el aislamiento por defecto del módulo.

## Comprobar el código con el compilador

Swift puede comprobar al compilar muchos de los posibles problemas de concurrencia (por ejemplo, que pasemos de un hilo a otro datos que no son seguros). Algunas comprobaciones se hacen siempre: por ejemplo, llamar sin `await` a un método de un actor desde fuera es un error de compilación. Pero muchas otras no están activadas por defecto en Xcode 15.

Para ampliarlas, en los *Build Settings* del proyecto busca `Strict Concurrency Checking`, que tiene tres niveles: `Minimal` (el valor por defecto), `Targeted` y `Complete`. Con `Complete`, Xcode mostrará *warnings* en el código que podría tener problemas. No lo necesitarás para los ejercicios, pero es interesante probarlo.

> En el **modo de lenguaje** Swift 6 las comprobaciones completas son obligatorias y lo que en Swift 5 eran *warnings* pasan a ser errores. Ojo: usar un compilador de Swift 6 (el de Xcode 16, por ejemplo) no implica compilar en modo Swift 6. En Xcode 16, por ejemplo, los proyectos nuevos siguen en modo Swift 5, y el modo se cambia en los *Build Settings* (`Swift Language Version`).
