//
//  PetView.swift
//  LetGoRunPet
//
//  伙伴（宠物）页（负责人：Leaves）
//

import SwiftUI

struct PetView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ZStack {
            // 浅草绿背景
            Color.themeBg
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {

                    Spacer(minLength: 12)

                    // 大宠物头像（先用 🐾 代替）
                    Text("🐾")
                        .font(.system(size: 96))
                        .frame(width: 200, height: 200)
                        .background(Color.themeYellow)
                        .cornerRadius(100)          // 圆形 = 正方形 + 超大圆角
                        .overlay(
                            RoundedRectangle(cornerRadius: 100)
                                .stroke(Color.themeBorder, lineWidth: 3)
                        )

                    // 名字
                    Text(store.pet.name)
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)

                    // 等级徽章
                    Text("Lv.\(store.pet.level)")
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeCard)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.themeGreen)
                        .cornerRadius(14)

                    // 经验条卡片
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("经验值")
                                .font(.system(.body, design: .rounded).weight(.semibold))
                                .foregroundColor(Color.themeText)

                            Spacer()

                            Text("\(store.pet.exp) / \(store.pet.maxExp)")
                                .font(.system(.footnote, design: .rounded))
                                .foregroundColor(Color.themeText.opacity(0.7))
                        }

                        ProgressView(value: Double(store.pet.exp), total: Double(store.pet.maxExp))
                            .tint(Color.themeGreen)   // 经验条用主色
                    }
                    .padding(18)
                    .background(Color.themeCard)
                    .cornerRadius(20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(Color.themeBorder, lineWidth: 2)
                    )

                    // 快乐值卡片
                    HStack {
                        Text("😊 快乐值")
                            .font(.system(.body, design: .rounded).weight(.semibold))
                            .foregroundColor(Color.themeText)

                        Spacer()

                        Text("\(store.pet.happiness)")
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeGreen)
                    }
                    .padding(18)
                    .background(Color.themeCard)
                    .cornerRadius(20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(Color.themeBorder, lineWidth: 2)
                    )

                    Spacer(minLength: 12)
                }
                .padding(.horizontal, 20)
            }
        }
    }
}

struct PetView_Previews: PreviewProvider {
    static var previews: some View {
        PetView()
            .environmentObject(AppStore())
    }
}
