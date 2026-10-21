import SwiftUI

struct FocusView: View {
    var body: some View {
        ZStack {
            Color.stage.ignoresSafeArea()

            VStack(spacing: 10) {
                Image(systemName: "timer")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.accent)

                Text("专注")
                    .font(.title3.bold())
                    .foregroundStyle(Color.text)

                Text("番茄钟 + 结算 Sheet（M4 待实现）")
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
            }
        }
    }
}

#Preview {
    FocusView()
}
