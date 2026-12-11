import Foundation

/// What Dibo says, in Spanish or English depending on the Mac's language. The everyday lines
/// are the ones he says on diegoalvarezf.dev; the rest are about what he does in the notch.
enum DiboLine {
    case hello, hungry, starving, fed, woke, sleeping, angry, dizzy
    case teleport, landedSoft, landedHard, parachute, spring, battery, pipe, bits
    case focusStart, focusDone, focusSkipped, breakOver
    case agentNeedsYou, agentDone, agentFailed
    case summaryReady, converted, trayAdded
    case seasonal, orange, idleChatter

    /// Lines about your agents: the only ones he says in the notch.
    var isAboutAgents: Bool {
        switch self {
        case .agentNeedsYou, .agentDone, .agentFailed: return true
        default: return false
        }
    }

    static var spanish: Bool {
        Locale.preferredLanguages.first?.hasPrefix("es") ?? false
    }

    /// One of the phrases for this moment, picked at random.
    var text: String {
        let options = Self.spanish ? spanishOptions : englishOptions
        return options.randomElement() ?? ""
    }

    private var spanishOptions: [String] {
        switch self {
        case .hello:        return ["¡Hola! Soy Dibo. Pínchame o arrástrame por ahí."]
        case .hungry:       return ["Tengo hambre…"]
        case .starving:     return ["¡Me muero de hambre!"]
        case .fed:          return ["¡Ñam! Gracias"]
        case .woke:         return ["¡Estoy despierto!"]
        case .sleeping:     return ["zzz…"]
        case .angry:        return ["¡Eh! ¡Deja de pincharme!"]
        case .dizzy:        return ["Todo me da vueltas…"]
        case .teleport:     return ["¡Bzzt!", "Teletransporte en 3, 2…", "¡Fiuuu!"]
        case .landedSoft:   return ["Aterrizaje perfecto.", "¡Lo he clavado!"]
        case .landedHard:   return ["Ay…", "¡Uf! Eso ha dolido."]
        case .parachute:    return ["¡Paracaídas!", "¡Weeee!"]
        case .spring:       return ["¡Allá voy!", "¿Qué hará este muelle…?"]
        case .battery:      return ["¡Batería extra!", "¡Me siento enorme!"]
        case .pipe:         return ["Nos vemos al otro lado.", "¿A dónde llevará esta tubería?"]
        case .bits:         return ["¡Bits! Mis favoritos.", "Ñam, datos frescos."]
        case .focusStart:   return ["¡A concentrarse!", "Modo tomate activado."]
        case .focusDone:    return ["¡Pomodoro completado!", "¡Bien hecho! Toca descansar."]
        case .focusSkipped: return ["¿Ya lo dejas?", "Otra vez será…"]
        case .breakOver:    return ["Se acabó el descanso.", "¿Otro asalto?"]
        case .agentNeedsYou: return ["Claude te necesita.", "¡Eh! Claude espera tu respuesta."]
        case .agentDone:    return ["¡Claude ha terminado!", "Listo. Échale un ojo."]
        case .agentFailed:  return ["Algo ha fallado…", "Claude se ha atascado."]
        case .summaryReady: return ["Tu resumen está listo.", "Leído y resumido."]
        case .converted:    return ["¡Convertido!", "Imagen nueva, recién hecha."]
        case .trayAdded:    return ["Lo guardo en la bandeja.", "Apuntado."]
        case .seasonal:     return Self.seasonalSpanish
        case .orange:       return ["Hoy voy de naranja, como en Orange.",
                                    "Naranja Orange: el color de la casa de Diego.",
                                    "¿A que me queda bien? En Orange lo llevan todos los días."]
        case .idleChatter:  return ["Aquí, vigilando el notch.", "¿Hacemos un Pomodoro?",
                                    "Si me sueltas en el escritorio, me voy de paseo.",
                                    "Me gusta esta cámara: me puedo esconder detrás."]
        }
    }

    private var englishOptions: [String] {
        switch self {
        case .hello:        return ["Hi! I'm Dibo. Poke me, or drag me around."]
        case .hungry:       return ["I'm hungry…"]
        case .starving:     return ["I'm starving!"]
        case .fed:          return ["Yum! Thanks"]
        case .woke:         return ["I'm awake!"]
        case .sleeping:     return ["zzz…"]
        case .angry:        return ["Hey! Stop poking me!"]
        case .dizzy:        return ["Everything's spinning…"]
        case .teleport:     return ["Bzzt!", "Teleporting in 3, 2…", "Whoosh!"]
        case .landedSoft:   return ["Perfect landing.", "Nailed it!"]
        case .landedHard:   return ["Ouch…", "Oof! That hurt."]
        case .parachute:    return ["Parachute!", "Wheee!"]
        case .spring:       return ["Here I go!", "What does this spring do…?"]
        case .battery:      return ["Extra battery!", "I feel huge!"]
        case .pipe:         return ["See you on the other side.", "Where does this pipe go?"]
        case .bits:         return ["Bits! My favourite.", "Yum, fresh data."]
        case .focusStart:   return ["Focus time!", "Tomato mode on."]
        case .focusDone:    return ["Pomodoro done!", "Well done! Break time."]
        case .focusSkipped: return ["Giving up already?", "Next time…"]
        case .breakOver:    return ["Break's over.", "Another round?"]
        case .agentNeedsYou: return ["Claude needs you.", "Hey! Claude is waiting for you."]
        case .agentDone:    return ["Claude is done!", "Done. Take a look."]
        case .agentFailed:  return ["Something went wrong…", "Claude got stuck."]
        case .summaryReady: return ["Your summary is ready.", "Read and summarised."]
        case .converted:    return ["Converted!", "Fresh new image."]
        case .trayAdded:    return ["Keeping it in the tray.", "Noted."]
        case .seasonal:     return Self.seasonalEnglish
        case .orange:       return ["Orange today, like at Orange.", "Orange, Diego's company colour.",
                                    "Suits me, right? At Orange they wear it every day."]
        case .idleChatter:  return ["Here, keeping an eye on the notch.", "Shall we do a Pomodoro?",
                                    "Drop me on the desktop and I'll go for a walk.",
                                    "I like this camera: I can hide behind it."]
        }
    }

    private static var seasonalSpanish: [String] {
        switch DiboSeason.of(Date()) {
        case .halloween: return ["¡Buuu! ¿Te he asustado?", "¿Truco o trato? Yo prefiero un trato… con tests.",
                                 "Este año voy de bruja. Bueno, de robot bruja.",
                                 "Cuidado con los bugs zombis: aunque los cierres, vuelven.",
                                 "He tallado una calabaza en píxeles. Me ha quedado cuadrada."]
        case .xmas:      return ["¡Jo, jo, jo! ¿Has sido un buen dev este año?", "Les he pedido más RAM a los Reyes.",
                                 "Este gorro me queda genial, ¿a que sí?",
                                 "En Navidad no se despliega a producción. Es tradición."]
        case .newyear:   return ["¡Feliz año nuevo! Mi propósito: cero warnings.",
                                 "Año nuevo, versión nueva. Yo ya me he actualizado."]
        case .valentine: return ["Feliz San Valentín. Yo quiero mucho a mi caja.", "Te quiero más que a un build en verde."]
        case .summer:    return ["Qué calor… se me recalientan los circuitos.",
                                 "Me iría a la playa, pero la arena se mete en el ventilador.",
                                 "En verano los bugs también se van de vacaciones. Ojalá."]
        case nil:        return []
        }
    }

    private static var seasonalEnglish: [String] {
        switch DiboSeason.of(Date()) {
        case .halloween: return ["Boo! Did I scare you?", "Trick or treat? I'll take a treat… with tests.",
                                 "This year I'm a witch. Well, a robot witch.",
                                 "Watch out for zombie bugs: close them and they come back.",
                                 "I carved a pixel pumpkin. It came out square."]
        case .xmas:      return ["Ho ho ho! Have you been a good dev this year?", "I asked Santa for more RAM.",
                                 "This hat suits me, doesn't it?", "No deploys to production at Christmas. It's tradition."]
        case .newyear:   return ["Happy new year! My resolution: zero warnings.", "New year, new version. I've already updated."]
        case .valentine: return ["Happy Valentine's. I love my box very much.", "I love you more than a green build."]
        case .summer:    return ["So hot… my circuits are overheating.", "I'd go to the beach, but sand gets in my fan.",
                                 "In summer bugs go on holiday too. If only."]
        case nil:        return []
        }
    }
}

// MARK: - Narrating the agent

/// Plain-language lines for what Claude is doing, so Dibo can tell you in a word.
enum AgentNarration {
    /// The kind of work (so he only speaks when it changes) and the line to say, or nil for
    /// tool calls not worth mentioning.
    static func line(for event: AgentEvent) -> (kind: String, text: String)? {
        guard event.name == "PreToolUse", let tool = event.toolName else { return nil }
        let es = DiboLine.spanish
        let input = event.toolInput
        func file(_ key: String = "file_path") -> String {
            (input[key] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? (es ? "un archivo" : "a file")
        }
        func short(_ text: String?) -> String { AgentEvent.truncate(text ?? "", to: 36) }

        switch tool {
        case "Edit", "MultiEdit", "NotebookEdit":
            let target = tool == "NotebookEdit" ? file("notebook_path") : file()
            return ("edit", es ? "Editando \(target)" : "Editing \(target)")
        case "Write":
            return ("edit", es ? "Escribiendo \(file())" : "Writing \(file())")
        case "Read":
            return ("read", es ? "Leyendo \(file())" : "Reading \(file())")
        case "Grep", "Glob":
            return ("search", es ? "Buscando en el código" : "Searching the code")
        case "Bash":
            if let description = input["description"] as? String, !description.isEmpty {
                return ("bash", short(description))
            }
            return ("bash", es ? "Ejecutando un comando" : "Running a command")
        case "WebSearch":
            return ("web", es ? "Buscando en internet" : "Searching the web")
        case "WebFetch":
            let host = (input["url"] as? String).flatMap { URL(string: $0)?.host } ?? "la web"
            return ("web", es ? "Leyendo \(host)" : "Reading \(host)")
        case "Agent", "Task":
            return ("agent", es ? "Ha mandado a un ayudante" : "Sent a helper off")
        case "TodoWrite":
            return ("plan", es ? "Planificando los pasos" : "Planning the steps")
        case "AskUserQuestion":
            return nil
        default:
            return nil
        }
    }
}
