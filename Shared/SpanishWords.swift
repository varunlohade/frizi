import Foundation

/// About 300 common Spanish words by part of speech. Plain code picks lesson decoys from here.
enum SpanishWords {
    enum Kind: CaseIterable { case noun, verb, adjective, adverb, function }

    static let noun = """
    casa mesa silla puerta ventana cama cocina baño calle ciudad pueblo país mundo playa mar río montaña parque \
    tienda mercado escuela oficina trabajo hospital iglesia museo cine teatro restaurante café hotel aeropuerto \
    estación tren coche autobús avión barco bicicleta camino viaje mapa libro carta papel lápiz teléfono \
    ordenador mensaje correo foto música canción película fiesta juego deporte fútbol perro gato pájaro pez \
    caballo árbol flor sol luna estrella lluvia nieve viento cielo agua leche vino cerveza té pan queso carne \
    pollo pescado arroz fruta manzana naranja sopa comida cena almuerzo desayuno dinero precio regalo ropa \
    zapato camisa vestido sombrero amigo amiga familia madre padre hermano hermana hijo hija abuelo abuela \
    niño niña hombre mujer gente doctor maestro jefe vecino novio novia día noche tarde semana mes año hora \
    minuto momento vez cumpleaños verano invierno lunes viernes domingo idea problema pregunta respuesta \
    palabra nombre vida amor tiempo
    """
    static let verb = """
    ser estar tener hacer ir venir ver dar decir saber poder querer llegar pasar deber poner parecer quedar \
    creer hablar llevar dejar seguir encontrar llamar pensar salir volver tomar conocer vivir sentir tratar \
    mirar contar empezar esperar buscar entrar trabajar escribir perder comer beber leer correr dormir abrir \
    cerrar jugar cantar bailar comprar pagar viajar aprender enseñar ayudar necesitar gustar soy eres es somos \
    son estoy estás está estamos están tengo tienes tiene voy vas va vamos van quiero puedo sé hago estaré \
    estarás estará seré será tendré iré irá haré veré podré llegaré comeremos vendré fui fue estuve tuve hice \
    comí hablé llegué
    """
    static let adjective = """
    bueno buena malo mala grande pequeño pequeña nuevo nueva viejo vieja joven alto alta bajo baja largo corto \
    feliz triste cansado cansada contento listo lista rápido lento fácil difícil caliente frío bonito bonita \
    feo rico pobre limpio sucio abierto cerrado lleno vacío primero último mejor peor
    """
    static let adverb = """
    mañana hoy ayer ahora luego después antes pronto tarde temprano siempre nunca ya todavía aquí allí allá \
    cerca lejos bien mal muy mucho poco más menos también tampoco casi solo juntos despacio rápidamente \
    anoche entonces
    """
    static let function = """
    el la los las un una unos unas de del al a en con sin por para sobre entre hasta desde y o pero que si \
    porque cuando donde como yo tú él ella nosotros ellos me te se nos le lo mi tu su este esta ese esa no
    """

    static func list(_ k: Kind) -> [String] {
        let s = switch k {
        case .noun: noun
        case .verb: verb
        case .adjective: adjective
        case .adverb: adverb
        case .function: function
        }
        return s.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    private static let byWord: [String: Kind] = {
        var d: [String: Kind] = [:]
        for k in Kind.allCases { for w in list(k) where d[w] == nil { d[w] = k } }
        return d
    }()

    /// The list's kind for a word, else a guess from its ending. Nouns by default.
    static func kind(of word: String) -> Kind {
        let w = word.lowercased()
        if let k = byWord[w] { return k }
        if w.hasSuffix("mente") { return .adverb }
        let verbEndings = ["ar", "er", "ir", "é", "á", "ás", "emos", "án", "aré", "eré", "iré", "amos", "ando", "iendo"]
        if verbEndings.contains(where: { w.hasSuffix($0) }) { return .verb }
        if ["oso", "osa", "ble", "ivo", "iva"].contains(where: { w.hasSuffix($0) }) { return .adjective }
        return .noun
    }

    /// `n` words of `kind`, none of them in `avoid` (case-insensitive).
    static func decoys(_ n: Int, kind: Kind, avoid: [String]) -> [String] {
        let skip = Set(avoid.map { $0.lowercased() })
        return Array(list(kind).filter { !skip.contains($0) }.shuffled().prefix(n))
    }
}
