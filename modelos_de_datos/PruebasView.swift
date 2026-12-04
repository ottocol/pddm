import SwiftUI
import CoreData

//Cada prueba crea su propio PersistenceController en memoria,
//así que siempre empieza con la base de datos vacía.
//Lo que escriben las pruebas aparece en pantalla.
struct PruebasView: View {
    @State private var salida = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button("Inversas") { salida = ""; pruebaInversas() }
                Button("Login repetido") { salida = ""; pruebaLoginRepetido() }
                Button("Borrados") { salida = ""; pruebaBorrados() }
            }
            .buttonStyle(.bordered)

            ScrollView {
                Text(salida)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
    }

    //en lugar de print, para que se vea también en la preview
    func escribir(_ texto: String) {
        salida += texto + "\n"
    }

    func pruebaInversas() {
        let contexto = PersistenceController(inMemory: true).container.viewContext
        do {
            let pepe = Usuario(context: contexto)
            pepe.login = "pepe"
            pepe.fechaAlta = Date()

            let ana = Usuario(context: contexto)
            ana.login = "ana"
            ana.fechaAlta = Date()

            let g = Grupo(context: contexto)
            g.nombre = "Quedada del viernes"
            g.fechaCreacion = Date()

            //a pepe lo añadimos desde el grupo y a ana desde el usuario
            g.addToMiembros(pepe)
            ana.addToGrupos(g)
            try contexto.save()

            escribir("Miembros del grupo:")
            if let miembros = g.miembros as? Set<Usuario> {
                for usuario in miembros {
                    escribir("  \(usuario.login ?? "")")
                }
            }
            escribir("Grupos de pepe: \(pepe.grupos?.count ?? 0)")
            escribir("Grupos de ana: \(ana.grupos?.count ?? 0)")
        } catch {
            escribir("ERROR: \(error)")
        }
    }

    func pruebaLoginRepetido() {
        let contexto = PersistenceController(inMemory: true).container.viewContext
        do {
            let u1 = Usuario(context: contexto)
            u1.login = "pepe"
            u1.fechaAlta = Date()
            try contexto.save()
            escribir("Guardado el primer pepe")

            let u2 = Usuario(context: contexto)
            u2.login = "pepe"
            u2.fechaAlta = Date()
            try contexto.save()
            escribir("Guardado el segundo pepe")
        } catch let error as NSError {
            escribir("ERROR, código \(error.code)")
            if error.code == NSManagedObjectConstraintMergeError {
                escribir("Ya existe un usuario con ese login")
            }
        }
    }

    func pruebaBorrados() {
        let contexto = PersistenceController(inMemory: true).container.viewContext
        do {
            let pepe = Usuario(context: contexto)
            pepe.login = "pepe"
            pepe.fechaAlta = Date()

            let g = Grupo(context: contexto)
            g.nombre = "Quedada del viernes"
            g.fechaCreacion = Date()
            g.addToMiembros(pepe)

            let m = Mensaje(context: contexto)
            m.texto = "hola a todos"
            m.fecha = Date()
            m.usuario = pepe
            m.grupo = g
            try contexto.save()
            escribir("Mensajes de pepe: \(pepe.mensajes?.count ?? 0)")

            //borramos el grupo: Cascade borra sus mensajes y Nullify lo quita de pepe
            contexto.delete(g)
            try contexto.save()
            escribir("Mensajes de pepe tras borrar el grupo: \(pepe.mensajes?.count ?? 0)")
            escribir("Grupos de pepe tras borrar el grupo: \(pepe.grupos?.count ?? 0)")
        } catch {
            escribir("ERROR: \(error)")
        }
    }
}

#Preview {
    PruebasView()
}