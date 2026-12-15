# 5.5 Concurrencia en Core Data

Core Data añade sus propias reglas a todo lo que hemos visto. Las ilustraremos con la aplicación de mensajería de sesiones anteriores, suponiendo que queremos importar en un grupo una gran cantidad de mensajes descargados de un servidor.

## La regla de oro

Cada contexto de Core Data tiene asociada una **cola**: una lista de trabajos que se ejecutan de uno en uno, por orden. Todo el código que usa el contexto debe ejecutarse en su cola. No es un hilo fijo: cada trabajo se ejecuta en el hilo que le asigne el sistema, pero nunca dos a la vez. Es la misma idea que un actor, que vimos en la sección anterior. La regla de oro de la concurrencia en Core Data es:

> **Un contexto, y los objetos que pertenecen a él, solo se pueden usar desde la cola de ese contexto.**

El `viewContext`, el que hemos usado hasta ahora, está asociado a la cola principal, es decir, al hilo principal. Por eso lo usamos desde las vistas, y por eso todo lo que hagamos con él ocupará el hilo principal. Si insertamos miles de objetos en el `viewContext`, la interfaz se bloqueará mientras tanto.

Si no respetamos la regla, Core Data no siempre da un error inmediato: muchas veces la app funcionará en las pruebas y fallará de forma aparentemente aleatoria más adelante, con datos corruptos o cierres inesperados. Más adelante veremos cómo detectar estos problemas.

## Contextos en segundo plano

Para hacer trabajo pesado con Core Data sin bloquear la interfaz, usaremos un **contexto en segundo plano**, asociado a una cola propia distinta de la principal. Lo creamos a partir del contenedor:

```swift
let contextoBg = PersistenceController.shared.container.newBackgroundContext()
```

Y todo el código que use este contexto o sus objetos debe ir dentro de una llamada a su método `perform`, que se encarga de ejecutarlo en la cola del contexto. Desde código asíncrono, `perform` se puede esperar con `await`.

Por ejemplo, supongamos que queremos **exportar** todos los mensajes a un archivo JSON. Con unos pocos mensajes daría igual dónde hacerlo, pero si hay miles, leerlos, convertirlos a JSON y escribir el archivo lleva su tiempo, y si lo hiciéramos con el `viewContext` la interfaz se quedaría congelada mientras tanto. Con un contexto en segundo plano, todo ese trabajo se hace en su cola:

```swift
//cómo se guarda cada mensaje en el archivo
struct MensajeExportado: Codable {
    let texto: String
    let fecha: Date
}

//devuelve el número de mensajes exportados
func exportarMensajes(a url: URL) async throws -> Int {
    let contextoBg = PersistenceController.shared.container.newBackgroundContext()
    return try await contextoBg.perform {
        //aquí podemos usar contextoBg y sus objetos
        let request = NSFetchRequest<Mensaje>(entityName: "Mensaje")
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Mensaje.fecha, ascending: true)]
        let mensajes = try contextoBg.fetch(request)
        //convertimos los objetos de Core Data en structs normales para codificarlos
        let exportados = mensajes.map {
            MensajeExportado(texto: $0.texto ?? "", fecha: $0.fecha ?? Date())
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(exportados).write(to: url)
        return exportados.count
    }
}
```

Desde la interfaz la llamamos dentro de una tarea, como cualquier función asíncrona:

```swift
Button("Exportar") {
    Task {
        do {
            let url = URL.documentsDirectory.appending(path: "mensajes.json")
            let cuantos = try await exportarMensajes(a: url)
            estado = "Exportados \(cuantos) mensajes"
        } catch {
            estado = "Error al exportar: \(error.localizedDescription)"
        }
    }
}
```

Mientras se exporta, el hilo principal queda libre y la app sigue respondiendo. Cuando termina, la tarea continúa en el hilo principal y muestra el resultado.

> El código dentro de `perform` no es asíncrono: no podemos usar `await` dentro. Es un bloque de código normal que Core Data ejecuta en la cola del contexto, y que puede lanzar errores (de ahí el `try` delante de `await`). Si el bloque devuelve un valor, `perform` lo devuelve también: aquí, el número de mensajes exportados.

> Fíjate en que todo lo que hacemos con los mensajes ocurre **dentro** del `perform`, y que lo único que sale de él es un número. No devolvemos los objetos `Mensaje`, porque fuera del `perform` no se podrían usar: lo veremos en el siguiente apartado.

> Fíjate en el papel de cada cosa en el ejemplo de lotes de más abajo: el bucle se ejecuta en el `MainActor`, pero cada `await contextoBg.perform` envía el trabajo pesado a la cola del contexto en segundo plano y deja libre el hilo principal mientras tanto.

> Una alternativa es `PersistenceController.shared.container.performBackgroundTask { contexto in ... }`, que crea un contexto en segundo plano nuevo y ejecuta el bloque en él.

## Los objetos no viajan entre contextos

Supongamos que queremos importar los mensajes en un grupo determinado, que el usuario ha elegido en la interfaz. Ese grupo es un objeto del `viewContext`, y por la regla de oro **no lo podemos usar dentro del `perform` del contexto en segundo plano**: ni leer sus propiedades ni relacionarlo con los mensajes nuevos. Si lo intentamos con la relación, Core Data lanzará una excepción (*Illegal attempt to establish a relationship between objects in different contexts*).

Lo que sí podemos pasar de un contexto a otro es el **identificador** del objeto, su `objectID`, que es el mismo en todos los contextos. En el otro contexto, el método `object(with:)` nos da "su versión" del objeto:

```swift
//en el hilo principal, con el grupo del viewContext
let idGrupo = grupo.objectID

try await contextoBg.perform {
    //el grupo, pero en el contexto en segundo plano
    let grupoBg = contextoBg.object(with: idGrupo) as! Grupo
    let mensaje = Mensaje(context: contextoBg)
    mensaje.texto = "Hola"
    mensaje.fecha = Date()
    mensaje.grupo = grupoBg
    try contextoBg.save()
}
```

Lo mismo en sentido contrario: si queremos usar en la interfaz un objeto creado en segundo plano, pasaremos su `objectID` y obtendremos el objeto del `viewContext` con `object(with:)`.

> Los datos "normales" (cadenas, números, fechas, arrays y `struct`s formados por ellos) sí se pueden pasar sin problemas de un contexto a otro, ya que se copian.

## Importar por lotes

Si vamos a importar una cantidad grande de datos, conviene hacerlo **por lotes**: insertar unos cientos de objetos, guardar, y pasar al siguiente lote. Así no acumulamos en memoria miles de objetos sin guardar. Además, si el bucle que recorre los lotes es asíncrono, entre lote y lote podemos actualizar la interfaz (por ejemplo, para mostrar el progreso) o comprobar si la tarea se ha cancelado.

```swift
struct MensajeJSON: Codable {
    let texto: String
    let fecha: Date
}

//en el MainActor: así, entre lote y lote, podemos actualizar la interfaz
@MainActor
func importar(_ datos: [MensajeJSON], en grupo: Grupo) async throws {
    let contextoBg = PersistenceController.shared.container.newBackgroundContext()
    let idGrupo = grupo.objectID
    let tamanoLote = 500

    for inicio in stride(from: 0, to: datos.count, by: tamanoLote) {
        let lote = datos[inicio..<min(inicio + tamanoLote, datos.count)]
        try await contextoBg.perform {
            let grupoBg = contextoBg.object(with: idGrupo) as! Grupo
            for dato in lote {
                let mensaje = Mensaje(context: contextoBg)
                mensaje.texto = dato.texto
                mensaje.fecha = dato.fecha
                mensaje.grupo = grupoBg
            }
            try contextoBg.save()
            //liberamos la memoria de los objetos ya guardados
            contextoBg.reset()
        }
        //aquí, entre lote y lote, estamos de nuevo en el hilo principal:
        //podríamos actualizar la interfaz o comprobar si nos han cancelado
    }
}
```

> El método `reset()` hace que el contexto "olvide" todos sus objetos, liberando la memoria. Después de llamarlo, los objetos que tuviéramos de ese contexto dejan de ser válidos. Por eso obtenemos `grupoBg` de nuevo en cada lote.

## Cómo llegan los cambios a la interfaz

Cuando guardamos el contexto en segundo plano, los cambios se escriben en la base de datos. Pero el `viewContext` es otro contexto, con sus propios objetos en memoria: ¿cómo se entera de los cambios?

Para ello hay que añadir esta línea al `PersistenceController`, justo después de cargar el almacén con `loadPersistentStores` (la plantilla de Core Data de Xcode ya la incluye, pero el `PersistenceController` que escribimos a mano no):

```swift
container.viewContext.automaticallyMergesChangesFromParent = true
```

Con esta opción activada, cada vez que otro contexto del mismo contenedor guarda cambios, el `viewContext` los incorpora automáticamente. Y como las vistas con `@FetchRequest` se actualizan cuando cambian los datos del `viewContext`, **la interfaz reflejará los mensajes importados sin que tengamos que hacer nada**.

> El nombre de la propiedad es un poco engañoso: el "padre" del `viewContext` no es otro contexto, sino el almacenamiento persistente. Lo que hace es incorporar los cambios que cualquier contexto guarde en él.

### Conflictos

Si el mismo objeto se modifica a la vez en dos contextos distintos y ambos lo guardan, el segundo `save` encontrará que el objeto ha cambiado desde que lo leyó. Qué ocurre entonces lo decide la *merge policy* del contexto, que vimos con las restricciones de valores únicos: por defecto, el `save` dará un error. Si preferimos que prevalezcan los cambios del contexto que guarda, podemos cambiar la política del contexto en segundo plano:

```swift
contextoBg.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump
```

## Detectar errores de concurrencia

Como hemos dicho, los errores de concurrencia en Core Data pueden pasar desapercibidos durante las pruebas. Para detectarlos, Core Data tiene un modo de depuración que hace que la app **se cierre inmediatamente** en cuanto se usa un contexto o uno de sus objetos desde una cola que no es la suya, indicando en qué línea.

Para activarlo, en `Product > Scheme > Edit Scheme...`, sección `Run`, pestaña `Arguments`, añade a `Arguments Passed On Launch`:

```
-com.apple.CoreData.ConcurrencyDebug 1
```

Es muy recomendable tenerlo activado siempre que se trabaje con varios contextos. Con él activado, verás en la consola el mensaje `CoreData: annotation: Core Data multi-threading assertions enabled.` al arrancar la app.

## Operaciones masivas

Todo lo que hemos hecho hasta ahora pasa por un contexto: para insertar mil mensajes, Core Data crea mil objetos en memoria, los guarda, y después los podemos liberar. Para operaciones realmente grandes existe otra posibilidad: las **operaciones masivas** (*batch requests*), que trabajan directamente sobre la base de datos, sin crear objetos en ningún contexto. Son muchísimo más rápidas, pero tienen limitaciones importantes:

- Como no pasan por ningún contexto, no ejecutan las validaciones del modelo ni ningún código de nuestras clases.
- **El `viewContext` no se entera de los cambios**, ni siquiera con `automaticallyMergesChangesFromParent`, que solo funciona con los cambios que se guardan desde un contexto. Hay que avisarle a mano, y si no lo hacemos, la interfaz seguirá mostrando los datos antiguos.

Se ejecutan con el método `execute` de un contexto, normalmente uno en segundo plano, dentro de su `perform`.

### Borrado masivo

`NSBatchDeleteRequest` borra todos los objetos que devuelva una *fetch request*. Por ejemplo, para borrar todos los mensajes de un grupo:

```swift
let idGrupo = grupo.objectID
let contextoBg = PersistenceController.shared.container.newBackgroundContext()

try await contextoBg.perform {
    //qué objetos queremos borrar. En el predicado podemos usar el objectID
    let request = NSFetchRequest<NSFetchRequestResult>(entityName: "Mensaje")
    request.predicate = NSPredicate(format: "grupo == %@", argumentArray: [idGrupo])

    let borrado = NSBatchDeleteRequest(fetchRequest: request)
    //queremos que nos devuelva los IDs de los objetos borrados
    borrado.resultType = .resultTypeObjectIDs
    let resultado = try contextoBg.execute(borrado) as? NSBatchDeleteResult

    //avisamos al viewContext de los mensajes borrados y del grupo, que también ha cambiado
    if let ids = resultado?.result as? [NSManagedObjectID] {
        NSManagedObjectContext.mergeChanges(fromRemoteContextSave: [NSDeletedObjectsKey: ids,
                                                                    NSUpdatedObjectsKey: [idGrupo]],
                                            into: [PersistenceController.shared.container.viewContext])
    }
}
```

> Fíjate en que la *fetch request* es de tipo `NSFetchRequest<NSFetchRequestResult>` y no `NSFetchRequest<Mensaje>`: es el tipo que pide `NSBatchDeleteRequest`.

!!! warning "Avisa también de los objetos relacionados"
    El borrado masivo no solo borra los mensajes: para mantener la relación, también actualiza en la base de datos el grupo al que pertenecían (Core Data cambia su número de versión). Por eso en el aviso al `viewContext` incluimos el grupo con la clave `NSUpdatedObjectsKey`: así el `viewContext` vuelve a leerlo de la base de datos.

    Si solo avisamos de los mensajes borrados, el grupo del `viewContext` se queda con la versión antigua. Si después lo modificamos (por ejemplo, añadiéndole mensajes nuevos) y lo guardamos, Core Data detecta que ha cambiado en la base de datos desde que lo leyó y el `save` falla con el error *Could not merge changes*, aunque los datos sean exactamente los mismos.

    Si borramos mensajes de varios grupos, hay que avisar de todos ellos. Cuando no sepamos cuáles son, podemos obtener los `objectID` de todos los grupos con una *fetch request* con `resultType = .managedObjectIDResultType`.

### Inserción masiva

`NSBatchInsertRequest` inserta los datos que le pasamos como un array de diccionarios, uno por objeto, con los nombres de los atributos como claves. Además de las limitaciones generales, **no permite establecer relaciones**: no podríamos indicar a qué grupo pertenece cada mensaje.

```swift
try await contextoBg.perform {
    let filas = datos.map { ["texto": $0.texto, "fecha": $0.fecha] as [String: Any] }
    let insercion = NSBatchInsertRequest(entity: Mensaje.entity(), objects: filas)
    insercion.resultType = .objectIDs
    let resultado = try contextoBg.execute(insercion) as? NSBatchInsertResult

    //avisamos al viewContext de los objetos insertados
    if let ids = resultado?.result as? [NSManagedObjectID] {
        NSManagedObjectContext.mergeChanges(fromRemoteContextSave: [NSInsertedObjectsKey: ids],
                                            into: [PersistenceController.shared.container.viewContext])
    }
}
```

En resumen: las operaciones masivas son la herramienta adecuada para borrar o importar grandes cantidades de datos sencillos, pero para todo lo demás (relaciones, validaciones, lógica propia), lo normal es trabajar con objetos en un contexto en segundo plano, como hemos visto en el resto de la sección.

## Contextos anidados como borrador (material de ampliación)

Hasta ahora todos los contextos que hemos usado guardan directamente en el almacenamiento persistente. Pero un contexto también puede tener como "padre" otro contexto. En ese caso, cuando hacemos `save()` en el contexto hijo, los cambios **no se guardan en disco**: solo pasan al contexto padre, en memoria. Y si descartamos el hijo sin guardar, sus cambios desaparecen sin dejar rastro.

Esto lo convierte en un **borrador**: podemos hacer cambios en él y decidir al final si los queremos o no. El caso típico es un formulario de edición con botones de "Guardar" y "Cancelar".

¿Por qué no editar directamente el objeto en el `viewContext`? Porque si el usuario cancela tendríamos que deshacer los cambios. Podríamos llamar a `viewContext.rollback()`, pero eso descarta **todos** los cambios no guardados del contexto, no solo los del formulario. Si la app guarda siempre en cuanto termina cada operación no habrá problema, pero si no es así podemos perder cambios que no tienen nada que ver con el formulario.

Para crear el borrador, creamos un contexto nuevo y le asignamos el `viewContext` como padre. Como lo vamos a usar desde la interfaz, el contexto tiene que trabajar en el hilo principal (`.mainQueueConcurrencyType`). Fíjate en que el objeto que editamos no es el original, sino su "copia" en el borrador, que obtenemos con su `objectID`, igual que hacíamos al pasar objetos a un contexto en segundo plano.

```swift
struct GrupoView: View {
    @Environment(\.managedObjectContext) private var contexto
    @ObservedObject var grupo: Grupo
    @State private var borrador: NSManagedObjectContext?
    @State private var editando = false

    var body: some View {
        Text(grupo.nombre ?? "")
            .toolbar {
                Button("Editar") {
                    let hijo = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
                    hijo.parent = contexto
                    borrador = hijo
                    editando = true
                }
            }
            .sheet(isPresented: $editando) {
                if let borrador {
                    //el formulario edita la copia del grupo que hay en el borrador
                    EditarGrupoView(grupo: borrador.object(with: grupo.objectID) as! Grupo)
                        .environment(\.managedObjectContext, borrador)
                }
            }
    }
}
```

En el formulario, "Cancelar" simplemente cierra la hoja: los cambios se quedan en el borrador, que nadie va a guardar. "Guardar" tiene que hacer **dos** `save()`: el del borrador pasa los cambios al `viewContext`, y el del `viewContext` los guarda en disco.

```swift
struct EditarGrupoView: View {
    @Environment(\.managedObjectContext) private var borrador
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var grupo: Grupo

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nombre", text: Binding(get: { grupo.nombre ?? "" },
                                                  set: { grupo.nombre = $0 }))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        do {
                            try borrador.save()           //los cambios pasan al viewContext
                            try borrador.parent?.save()   //y ahora sí, se guardan en disco
                        } catch {
                            print("Error al guardar: \(error)")
                        }
                        dismiss()
                    }
                }
            }
        }
    }
}
```

> El error más habitual con los contextos anidados es pensar que con `save()` en el hijo los datos ya están guardados. Si olvidamos el `save()` del padre, los cambios se verán en la app, pero se perderán al cerrarla.

En el borrador podemos hacer cualquier cambio: modificar atributos, cambiar relaciones o crear objetos nuevos. Al guardar el borrador, todo pasa al `viewContext` y la interfaz se actualiza igual que si lo hubiéramos hecho directamente en él.

> En versiones antiguas de iOS los contextos anidados también se usaban para guardar en segundo plano, poniendo un contexto privado como padre del principal. Con `NSPersistentContainer` ya no es necesario: el trabajo pesado se hace en contextos en segundo plano, como hemos visto en esta sección.
