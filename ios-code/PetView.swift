import SwiftUI

struct PetView: View {
    private let pet: MockPet = mockPet

    var body: some View {
        ZStack {
            Color.stage.ignoresSafeArea()

            VStack(spacing: 18) {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(Color.accent)
                    .frame(width: 132, height: 132)
                    .background(Color.card, in: Circle())

                VStack(spacing: 4) {
                    Text(pet.name)
                        .font(.title.bold())
                        .foregroundStyle(Color.text)

                    Text("Lv.\(pet.level)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accent)
                }

                VStack(spacing: 8) {
                    ProgressView(value: Double(pet.exp), total: Double(pet.maxExp))
                        .progressViewStyle(.linear)
                        .tint(Color.accent)
                        .scaleEffect(x: 1, y: 1.6, anchor: .center)
                        .frame(maxWidth: 240)

                    Text("\(pet.exp) / \(pet.maxExp) EXP")
                        .font(.caption)
                        .foregroundStyle(Color.textSecondary)
                }

                HStack(spacing: 8) {
                    Text("快乐值")
                        .font(.subheadline)
                        .foregroundStyle(Color.textSecondary)

                    Text("\(pet.happiness)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.text)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(Color.card, in: Capsule())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
        }
    }
}

#Preview {
    PetView()
}
