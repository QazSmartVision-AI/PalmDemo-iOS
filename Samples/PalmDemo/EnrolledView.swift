import SwiftUI

/// Grid of enrolled people with their initials.
struct EnrolledView: View {
    @State private var people: [Person] = []
    @State private var deleting: Person?
    @State private var confirmAll = false
    @State private var failure: String?

    private var store: PalmStore { DemoEngine.shared.store() }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(people) { person in card(person) }
            }
            .padding()
        }
        .overlay {
            if people.isEmpty {
                VStack(spacing: 8) {
                    Text("No palms enrolled").font(.headline)
                    Text("Use Enroll palm on the home screen to add people.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding()
            }
        }
        .background(Color.screen)
        .navigationTitle("Enrolled palms")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !people.isEmpty {
                Button("Delete all") { confirmAll = true }
            }
        }
        .onAppear { people = store.people }
        .alert("Delete \(deleting?.name ?? "")?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { person in
            Button("Delete", role: .destructive) { change { try store.delete(person.id) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Their palm data will be removed from this device.")
        }
        .alert("Delete all enrolled palms?", isPresented: $confirmAll) {
            Button("Delete all", role: .destructive) { change { try store.clear() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Everyone's palm data will be removed from this device.")
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    private func card(_ person: Person) -> some View {
        VStack(spacing: 8) {
            Avatar(name: person.name, size: 96)
            Text(person.name).font(.headline).lineLimit(1)
            Text("\(person.photoCount == 1 ? "1 photo" : "\(person.photoCount) photos")\n"
                 + person.enrolledAt.formatted(date: .numeric, time: .omitted))
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button(role: .destructive) { deleting = person } label: { Image(systemName: "trash") }
                .accessibilityLabel("Delete \(person.name)")
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func change(_ action: () throws -> Void) {
        do { try action() } catch { failure = error.localizedDescription }
        people = store.people
    }
}
