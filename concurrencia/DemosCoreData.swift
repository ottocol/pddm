//  Demos de la sesión de concurrencia en Core Data
//  Xcode 15 / Swift 5.9 / iOS 17
//
//  Para usarlas: crear un proyecto iOS App (SwiftUI, Storage: None), añadir este archivo
//  y poner DemosCoreDataView() en lugar de ContentView() en el archivo de la app.
//
//  El archivo es autocontenido: el modelo de datos (Grupo y Mensaje, como en la app de
//  mensajería) se define en código, así que no hace falta crear un .xcdatamodeld.
//
//  Para la demo 2, conviene activar la depuración de concurrencia de Core Data:
//  Product > Scheme > Edit Scheme... > Run > Arguments > Arguments Passed On Launch:
//  -com.apple.CoreData.ConcurrencyDebug 1

import SwiftUI
import CoreData

// MARK: - Modelo de datos (en código, para no necesitar un .xcdatamodeld)
//(las clases que genera Xcode ya son Identifiable; aquí, al escribirlas a mano, hay que indicarlo)

@objc(Grupo)
final class Grupo: NSManagedObject, Identifiable {
    @NSManaged var nombre: String?
    @NSManaged var mensajes: NSSet?
}

@objc(Mensaje)
final class Mensaje: NSManagedObject, Identifiable {
    @NSManaged var texto: String?
    @NSManaged var fecha: Date?
    @NSManaged var grupo: Grupo?
}

enum ModeloDemos {
    //un único modelo compartido (ver la sesión 3: evita problemas con varias copias)
    static let modelo: NSManagedObjectModel = {
        func atributo(_ nombre: String, _ tipo: NSAttributeType) -> NSAttributeDescription {
            let a = NSAttributeDescription()
            a.name = nombre
            a.attributeType = tipo
            a.isOptional = true
            return a
        }

        let grupo = NSEntityDescription()
        grupo.name = "Grupo"
        grupo.managedObjectClassName = "Grupo"

        let mensaje = NSEntityDescription()
        mensaje.name = "Mensaje"
        mensaje.managedObjectClassName = "Mensaje"

        //Grupo.mensajes (a muchos, Cascade) <-> Mensaje.grupo (a uno, Nullify)
        let mensajes = NSRelationshipDescription()
        mensajes.name = "mensajes"
        mensajes.destinationEntity = mensaje
        mensajes.minCount = 0
        mensajes.maxCount = 0   //0 = sin límite: relación "a muchos"
        mensajes.deleteRule = .cascadeDeleteRule

        let grupoDelMensaje = NSRelationshipDescription()
        grupoDelMensaje.name = "grupo"
        grupoDelMensaje.destinationEntity = grupo
        grupoDelMensaje.minCount = 0
        grupoDelMensaje.maxCount = 1
        grupoDelMensaje.deleteRule = .nullifyDeleteRule

        mensajes.inverseRelationship = grupoDelMensaje
        grupoDelMensaje.inverseRelationship = mensajes

        grupo.properties = [atributo("nombre", .stringAttributeType), mensajes]
        mensaje.properties = [atributo("texto", .stringAttributeType),
                              atributo("fecha", .dateAttributeType),
                              grupoDelMensaje]

        let modelo = NSManagedObjectModel()
        modelo.entities = [grupo, mensaje]
        return modelo
    }()
}

final class PersistenciaDemos {
    static let shared = PersistenciaDemos()
    let container: NSPersistentContainer

    init() {
        container = NSPersistentContainer(name: "DemosCoreData", managedObjectModel: ModeloDemos.modelo)
        container.loadPersistentStores { _, error in
            if let error {
                fatalError("Error al cargar el almacén persistente: \(error)")
            }
        }
        //los cambios guardados por otros contextos llegan al viewContext
        container.viewContext.automaticallyMergesChangesFromParent = true
    }
}

//cómo vendría cada mensaje descargado del servidor
struct MensajeJSON: Codable {
    let texto: String
    let fecha: Date
}

// MARK: - Vista principal

struct DemosCoreDataView: View {
    var body: some View {
        TabView {
            PanelDemos()
                .tabItem { Label("Demos", systemImage: "play.circle") }
            ListaMensajes()
                .tabItem { Label("Mensajes", systemImage: "list.bullet") }
        }
        .environment(\.managedObjectContext, PersistenciaDemos.shared.container.viewContext)
    }
}

#Preview {
    DemosCoreDataView()
}

// MARK: - Panel con las demos

@MainActor
struct PanelDemos: View {
    @Environment(\.managedObjectContext) private var contexto
    @FetchRequest(sortDescriptors: []) private var mensajes: FetchedResults<Mensaje>

    @State private var mensaje = "Listo"
    @State private var mezclarCambios = true
    //mensajes borrados sin avisar al viewContext: se avisa de ellos en el siguiente borrado avisando
    @State private var idsSinAvisar: [NSManagedObjectID] = []

    let numMensajes = 20_000
    let contenedor = PersistenciaDemos.shared.container

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        //reloj que se actualiza 10 veces por segundo desde el hilo principal:
                        //si se para, el hilo principal está bloqueado. (Un ProgressView no
                        //sirve: su animación la hace el sistema y sigue girando igualmente)
                        TimelineView(.periodic(from: .now, by: 0.1)) { reloj in
                            Text(reloj.date, format: .dateTime.minute().second().secondFraction(.fractional(1)))
                                .monospacedDigit()
                        }
                        Text("Mensajes en el viewContext: \(mensajes.count)")
                    }
                    Text(mensaje)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Si el reloj se para, el hilo principal está bloqueado")
                }

                Section("Demo 1 · Hilo principal") {
                    Button("Importar \(numMensajes) en el viewContext") {
                        importarEnPrincipal()
                    }
                }

                Section("Demo 2 · Objetos entre contextos") {
                    Button("Usar el grupo del viewContext (la app se cierra)") {
                        Task { await relacionarMal() }
                    }
                    Button("Usar el objectID del grupo") {
                        Task { await relacionarBien() }
                    }
                }

                Section("Demo 3 · Segundo plano, por lotes") {
                    Button("Importar \(numMensajes) en segundo plano") {
                        Task { await importarEnSegundoPlano() }
                    }
                }

                Section("Demo 4 · Cómo llegan los cambios a la interfaz") {
                    Toggle("automaticallyMergesChangesFromParent", isOn: $mezclarCambios)
                        .onChange(of: mezclarCambios) { _, activado in
                            contexto.automaticallyMergesChangesFromParent = activado
                        }
                }

                Section("Demo 5 · Borrado masivo") {
                    Button("Borrar todo sin avisar al viewContext", role: .destructive) {
                        Task { await borrarTodo(avisando: false) }
                    }
                    Button("Borrar todo avisando al viewContext", role: .destructive) {
                        Task { await borrarTodo(avisando: true) }
                    }
                }

                Section("Demo 6 · Inserción masiva") {
                    Button("Insertar \(numMensajes) con NSBatchInsertRequest") {
                        Task { await insercionMasiva() }
                    }
                }
            }
            .navigationTitle("Core Data")
        }
    }

    // MARK: Funciones auxiliares

    //simula los datos descargados de un servidor
    func datosDePrueba() -> [MensajeJSON] {
        (1...numMensajes).map { i in
            MensajeJSON(texto: "Mensaje \(i)", fecha: Date(timeIntervalSinceNow: Double(i)))
        }
    }

    //el grupo en el que importamos, del viewContext (lo crea si no existe)
    func grupoDemo() -> Grupo {
        let request = NSFetchRequest<Grupo>(entityName: "Grupo")
        request.fetchLimit = 1
        if let grupo = try? contexto.fetch(request).first {
            return grupo
        }
        let grupo = Grupo(context: contexto)
        grupo.nombre = "Quedada del viernes"
        try? contexto.save()
        return grupo
    }

    func segundos(desde inicio: Date) -> String {
        String(format: "%.1f", Date().timeIntervalSince(inicio))
    }

    // MARK: Demo 1: importar en el hilo principal

    //todo en el viewContext: la interfaz se congela mientras tanto
    func importarEnPrincipal() {
        let datos = datosDePrueba()
        let grupo = grupoDemo()
        let inicio = Date()
        for dato in datos {
            let nuevo = Mensaje(context: contexto)
            nuevo.texto = dato.texto
            nuevo.fecha = dato.fecha
            nuevo.grupo = grupo
        }
        do {
            try contexto.save()
            mensaje = "Importados \(datos.count) en \(segundos(desde: inicio)) s (hilo principal)"
        } catch {
            contexto.rollback()
            mensaje = "Error: \(error.localizedDescription)"
        }
    }

    // MARK: Demo 2: objetos entre contextos

    //MAL: usa un objeto del viewContext dentro del perform de otro contexto.
    //La app se cierra con "Illegal attempt to establish a relationship between
    //objects in different contexts" (o antes, si está activado ConcurrencyDebug)
    func relacionarMal() async {
        let grupo = grupoDemo()     //objeto del viewContext
        let bg = contenedor.newBackgroundContext()
        do {
            try await bg.perform {
                let nuevo = Mensaje(context: bg)
                nuevo.texto = "Hola (mal)"
                nuevo.fecha = Date()
                nuevo.grupo = grupo    //¡objeto de otro contexto!
                try bg.save()
            }
        } catch {
            mensaje = "Error: \(error.localizedDescription)"
        }
    }

    //BIEN: pasamos el objectID y obtenemos "su versión" del grupo en el otro contexto
    func relacionarBien() async {
        let idGrupo = grupoDemo().objectID
        let bg = contenedor.newBackgroundContext()
        do {
            try await bg.perform {
                let grupoBg = bg.object(with: idGrupo) as! Grupo
                let nuevo = Mensaje(context: bg)
                nuevo.texto = "Hola desde segundo plano"
                nuevo.fecha = Date()
                nuevo.grupo = grupoBg
                try bg.save()
            }
            mensaje = "Mensaje creado en segundo plano usando el objectID"
        } catch {
            mensaje = "Error: \(error.localizedDescription)"
        }
    }

    // MARK: Demo 3: importar en segundo plano, por lotes

    func importarEnSegundoPlano() async {
        let datos = datosDePrueba()
        let idGrupo = grupoDemo().objectID
        let bg = contenedor.newBackgroundContext()
        let inicio = Date()
        var importados = 0
        do {
            for desde in stride(from: 0, to: datos.count, by: 500) {
                let lote = datos[desde..<min(desde + 500, datos.count)]
                try await bg.perform {
                    let grupoBg = bg.object(with: idGrupo) as! Grupo
                    for dato in lote {
                        let nuevo = Mensaje(context: bg)
                        nuevo.texto = dato.texto
                        nuevo.fecha = dato.fecha
                        nuevo.grupo = grupoBg
                    }
                    try bg.save()
                    bg.reset()
                }
                //de vuelta en el hilo principal: mostramos el progreso
                importados += lote.count
                mensaje = "Importados \(importados) de \(datos.count)..."
            }
            mensaje = "Importados \(importados) en \(segundos(desde: inicio)) s (segundo plano)"
        } catch {
            mensaje = "Error: \(error.localizedDescription)"
        }
    }

    // MARK: Demo 5: borrado masivo

    //sin avisar, la lista sigue mostrando los mensajes aunque ya no estén en la BD
    func borrarTodo(avisando: Bool) async {
        let bg = contenedor.newBackgroundContext()
        let viewContext = contexto
        //los que se borraron antes sin avisar ya no están en la BD, así que el borrado
        //no los devuelve: si no los añadimos, el viewContext no se enteraría nunca
        let pendientes = idsSinAvisar
        do {
            let ids = try await bg.perform {
                let request = NSFetchRequest<NSFetchRequestResult>(entityName: "Mensaje")
                let borrado = NSBatchDeleteRequest(fetchRequest: request)
                borrado.resultType = .resultTypeObjectIDs
                let resultado = try bg.execute(borrado) as? NSBatchDeleteResult
                let ids = resultado?.result as? [NSManagedObjectID] ?? []
                if avisando {
                    //el borrado también cambia en la BD los grupos de los mensajes borrados
                    //(su versión), así que avisamos de ellos como actualizados. Si no, al
                    //modificar después un grupo en el viewContext, save() daría
                    //"Could not merge changes"
                    let peticion = NSFetchRequest<NSManagedObjectID>(entityName: "Grupo")
                    peticion.resultType = .managedObjectIDResultType
                    let idsGrupos = try bg.fetch(peticion)
                    NSManagedObjectContext.mergeChanges(
                        fromRemoteContextSave: [NSDeletedObjectsKey: ids + pendientes,
                                                NSUpdatedObjectsKey: idsGrupos],
                        into: [viewContext])
                }
                return ids
            }
            if avisando {
                idsSinAvisar = []
            } else {
                idsSinAvisar += ids
            }
            mensaje = "Borrados \(ids.count) mensajes" + (avisando ? "" : " (sin avisar al viewContext)")
        } catch {
            mensaje = "Error: \(error.localizedDescription)"
        }
    }

    // MARK: Demo 6: inserción masiva

    //muy rápida, pero no permite relaciones: los mensajes quedan sin grupo
    func insercionMasiva() async {
        let datos = datosDePrueba()
        let bg = contenedor.newBackgroundContext()
        let viewContext = contexto
        let inicio = Date()
        do {
            let insertados = try await bg.perform {
                let filas = datos.map { ["texto": $0.texto, "fecha": $0.fecha] as [String: Any] }
                let insercion = NSBatchInsertRequest(entityName: "Mensaje", objects: filas)
                insercion.resultType = .objectIDs
                let resultado = try bg.execute(insercion) as? NSBatchInsertResult
                let ids = resultado?.result as? [NSManagedObjectID] ?? []
                NSManagedObjectContext.mergeChanges(
                    fromRemoteContextSave: [NSInsertedObjectsKey: ids],
                    into: [viewContext])
                return ids.count
            }
            mensaje = "Insertados \(insertados) en \(segundos(desde: inicio)) s (masiva, sin grupo)"
        } catch {
            mensaje = "Error: \(error.localizedDescription)"
        }
    }
}

// MARK: - Lista de mensajes

@MainActor
struct ListaMensajes: View {
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \Mensaje.fecha, ascending: false)])
    private var mensajes: FetchedResults<Mensaje>

    var body: some View {
        NavigationStack {
            List(mensajes) { mensaje in
                VStack(alignment: .leading) {
                    Text(mensaje.texto ?? "")
                    Text(mensaje.grupo?.nombre ?? "Sin grupo")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("\(mensajes.count) mensajes")
        }
    }
}
