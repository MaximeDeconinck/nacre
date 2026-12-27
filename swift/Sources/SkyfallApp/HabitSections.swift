import SkyfallCore
import SkyfallL10n
import SwiftUI

/// How fast Nacre clicks and moves.
struct GesturePaceSection: View {
    @AppStorage(GesturePace.key) private var pace = GesturePace.balanced

    var body: some View {
        Section {
            Picker(L10n.app.say("Vitesse des gestes", "Speed of the gestures"), selection: $pace) {
                Text(L10n.app.say("Posée", "Calm")).tag(GesturePace.calm)
                Text(L10n.app.say("Équilibrée", "Balanced")).tag(GesturePace.balanced)
                Text(L10n.app.say("Rapide", "Fast")).tag(GesturePace.fast)
            }
            .pickerStyle(.segmented)
        } footer: {
            Text(L10n.app.say("« Posée » laisse le temps de suivre chaque geste. « Rapide » va droit au but.", "“Calm” gives you time to follow each gesture. “Fast” goes straight to the point."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// What the person wants in every text, with a way to take each back.
struct StandingOrdersSection: View {
    @State private var orders = StandingOrderStore().orders.all
    @State private var draft = ""

    var body: some View {
        Section {
            ForEach(orders, id: \.self) { order in
                LabeledContent(order) {
                    Button(L10n.app.say("Retirer", "Remove")) { keep(orders.filter { $0 != order }) }
                        .controlSize(.small)
                        .accessibilityLabel(L10n.app.say("Oublier la consigne \(order)", "Forget \(order)"))
                }
            }
            TextField(L10n.app.say("Nouvelle consigne", "New instruction"), text: $draft, prompt: Text(L10n.app.say("Signe toujours Max", "Always sign Max")))
                .onSubmit(add)
        } header: {
            Text(L10n.app.say("Consignes permanentes", "Standing instructions"))
        } footer: {
            Text(L10n.app.say("Suivies dans chaque texte que Nacre écrit. À la voix : « signe toujours Max », « tutoie toujours », « oublie la consigne sur la signature ».", "Followed in every text Nacre writes. Out loud: “always sign Max”, “always keep it short”, “forget the instruction about signing”."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            let now = StandingOrderStore().orders.all
            if now != orders { orders = now }
        }
    }

    private func add() {
        let order = draft.trimmingCharacters(in: .whitespaces)
        guard !order.isEmpty else { return }
        _ = StandingOrderStore().apply(.add(order))
        orders = StandingOrderStore().orders.all
        draft = ""
    }

    private func keep(_ all: [String]) {
        UserDefaults.standard.set(all, forKey: StandingOrderStore.key)
        orders = all
    }
}

/// What comes back on its day.
struct RoutinesSection: View {
    @State private var routines: [Routine]

    /// `shown` stands in for the kept ones, for a picture.
    init(shown: [Routine]? = nil) { _routines = State(initialValue: shown ?? RoutineStore().all) }

    var body: some View {
        Section {
            ForEach(routines) { routine in
                LabeledContent {
                    Button(L10n.app.say("Retirer", "Remove")) { keep(routines.filter { $0.id != routine.id }) }
                        .controlSize(.small)
                        .accessibilityLabel(L10n.app.say("Oublier la routine \(routine.what)", "Forget the routine \(routine.what)"))
                } label: {
                    Text(routine.what.prefix(1).uppercased() + routine.what.dropFirst())
                    Text(routine.spokenWhen(in: L10n.app.say("fr", "en") == "fr" ? .french : .english))
                }
                Toggle(L10n.app.say("Demander avant de commencer", "Ask before starting"), isOn: Binding(
                    get: { routine.asks },
                    set: { asks in keep(routines.map { var one = $0; if one.id == routine.id { one.asks = asks }; return one }) }
                ))
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        } header: {
            Text(L10n.app.say("Routines", "Routines"))
        } footer: {
            Text(L10n.app.say("À la voix : « le 1er du mois, range mes factures », « tous les lundis à 9 h, ouvre mes mails ». Nacre doit être ouvert.", "Out loud: “on the first of the month, sort my bills”, “every Monday at 9, open my emails”. Nacre has to be open."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            let now = RoutineStore().all
            if now != routines { routines = now }
        }
    }

    private func keep(_ all: [Routine]) {
        RoutineStore().all = all
        routines = all
    }
}

/// The tasks that were shown once, with their steps, and a way to forget them.
struct ShownSection: View {
    @State private var tasks: [Shown]

    /// `shown` stands in for the kept ones, for a picture.
    init(shown: [Shown]? = nil) { _tasks = State(initialValue: shown ?? ShownStore().all) }

    var body: some View {
        Section {
            ForEach(tasks, id: \.id) { task in
                LabeledContent {
                    Button(L10n.app.say("Oublier", "Forget")) {
                        ShownStore().forget(task.id)
                        tasks.removeAll { $0.id == task.id }
                    }
                    .controlSize(.small)
                    .accessibilityLabel(L10n.app.say("Oublier la tâche \(task.name)", "Forget the task \(task.name)"))
                } label: {
                    Text(task.name.prefix(1).uppercased() + task.name.dropFirst())
                    Text(task.lines.enumerated().map { $0.offset == 0 ? $0.element : $0.element.prefix(1).lowercased() + $0.element.dropFirst() }.joined(separator: ", ")).lineLimit(3)
                }
            }
        } header: {
            Text(L10n.app.say("Tâches montrées", "Tasks you showed"))
        } footer: {
            Text(L10n.app.say("« Regarde, je te montre comment déclarer mes soins » : fais-le une fois, puis dis « c’est fini ». Nacre retient les boutons et ce que tu écris dans les champs, jamais les mots de passe.", "“Watch me, I’ll show you how to log my receipts”: do it once, then say “done”. Nacre keeps the buttons and what you write in the fields, never passwords."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            let now = ShownStore().all
            if now != tasks { tasks = now }
        }
    }
}

/// The yeses that are remembered, each with a way to take it back.
struct HabitsSection: View {
    @AppStorage(HabitStore.switchKey) private var learns = true
    @State private var habits: [Habit]

    /// `shown` stands in for the kept ones, for a picture.
    init(shown: [Habit]? = nil) { _habits = State(initialValue: shown ?? HabitStore().all) }

    var body: some View {
        Section {
            Toggle(L10n.app.say("Retenir mes « oui »", "Remember my yeses"), isOn: $learns)
            ForEach(habits.prefix(30), id: \.self) { habit in
                LabeledContent {
                    Button(L10n.app.say("Oublier", "Forget")) {
                        HabitStore().forget(habit)
                        habits = HabitStore().all
                    }
                    .controlSize(.small)
                    .accessibilityLabel(L10n.app.say("Oublier \(habit.said)", "Forget \(habit.said)"))
                } label: {
                    Text(L10n.app.say("« \(habit.said) »", "“\(habit.said)”"))
                    Text(L10n.app.say("\(habit.control), dans \(habit.appName)", "\(habit.control), in \(habit.appName)"))
                }
            }
            if habits.count > 1 {
                Button(L10n.app.say("Tout oublier", "Forget everything"), role: .destructive) {
                    HabitStore().clear()
                    habits = []
                }
            }
        } header: {
            Text(L10n.app.say("Habitudes", "Habits"))
        } footer: {
            Text(L10n.app.say("Quand tu réponds oui à « Voulais-tu dire… ? », Nacre ne redemande plus dans cette app. Payer, supprimer et envoyer demandent toujours. Pour revenir en arrière : « non, pas ça ».", "When you say yes to “Did you mean…?”, Nacre stops asking in that app. Paying, deleting and sending always ask. To take it back: “no, not that”."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            let now = HabitStore().all
            if now != habits { habits = now }
        }
    }
}
