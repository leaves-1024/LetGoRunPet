//
//  FocusView.swift
//  LetGoRunPet
//
//  Focus page（By Chin Ho Yin）
//

import SwiftUI
import Combine

struct FocusView: View {
    var goal: Goal

    /// 從「專注」Tab 直接進來時，用一個 25 分鐘的預設目標
    init(goal: Goal = Goal(title: "專注計時",
                           estimatedMinutes: 25,
                           startTime: Date(),
                           endTime: Date().addingTimeInterval(25 * 60),
                           priority: .medium)) {
        self.goal = goal
    }
    @State private var timeRemaining: Double = 0
    @State private var totalTime: Double = 0
    @State private var isRunning: Bool = false
    @State private var isPaused: Bool = false
    @State private var selectedMinutes: Int = 0
    @State private var isBreak: Bool = false
    @State private var breakMinutes: Int = 5
    
    // 用來儲存今日累計的秒數和日期
    @AppStorage("todayFocusSeconds") private var todayFocusSeconds: Double = 0
    @AppStorage("lastFocusDate") private var lastFocusDate: String = ""
    
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    
    var body: some View {
        ZStack {
            (isBreak ? Color(red: 0.90, green: 0.95, blue: 1.0) : Color.themeBg)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.5), value: isBreak)

            VStack(spacing: 24) {
                Text("Focus")
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                Spacer()

                ZStack {
                    Circle()
                        .stroke(Color.themeBorder.opacity(0.35), lineWidth: 30)

                    Circle()
                        .trim(from: 0, to: CGFloat(timeRemaining / totalTime))
                        .stroke(
                            isBreak ? Color.blue.opacity(0.8) : Color.themeGreen,
                            style: StrokeStyle(lineWidth: 30, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: timeRemaining)

                    VStack(spacing: 8) {
                        Text(formatTime(timeRemaining))
                            .font(.system(size: 52, weight: .bold, design: .rounded))
                            .foregroundColor(isBreak ? Color(red: 0.2, green: 0.4, blue: 0.6) : Color.themeText)

                        Text(isBreak ? "Break Time" : "Focus Time")
                            .font(.system(.footnote, design: .rounded))
                            .foregroundColor(Color.themeText.opacity(0.6))
                        
                        Text(isBreak ? "Break Time" : "Focus Time")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundColor(Color.themeText.opacity(0.4))
                    }
                }
                .frame(width: 270, height: 270)

                Spacer()

                VStack(spacing: 12) {
                    HStack(spacing: 0) {
                        Button(action: {
                            isBreak = false
                            updateTime()
                        }) {
                            Text("Focus")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(!isBreak ? Color.themeText : Color.themeText.opacity(0.4))
                                .padding(.vertical, 6)
                                .padding(.horizontal, 16)
                                .background(!isBreak ? Color.white : Color.clear)
                                .cornerRadius(15)
                        }
                        
                        Button(action: {
                            isBreak = true
                            updateTime()
                        }) {
                            Text("Break")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(isBreak ? Color.themeText : Color.themeText.opacity(0.4))
                                .padding(.vertical, 6)
                                .padding(.horizontal, 16)
                                .background(isBreak ? Color.white : Color.clear)
                                .cornerRadius(15)
                        }
                    }
                    .padding(4)
                    .background(Color.black.opacity(0.05))
                    .cornerRadius(20)
                    
                    HStack(spacing: 20) {
                        Button(action: {
                            if isBreak {
                                if breakMinutes > 5 {
                                    breakMinutes -= 5
                                    updateTime()
                                }
                            } else {
                                if selectedMinutes > 5 {
                                    selectedMinutes -= 5
                                    updateTime()
                                }
                            }
                        }) {
                            Image(systemName: "minus")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(Color.themeText)
                                .frame(width: 36, height: 36)
                                .background(Color.themeBorder.opacity(0.5))
                                .clipShape(Circle())
                        }
                        
                        Text("\(isBreak ? breakMinutes : selectedMinutes) Mins")
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeText)
                            .frame(width: 80)
                            .animation(.none, value: isBreak)
                        
                        Button(action: {
                            if isBreak {
                                if breakMinutes < 60 {
                                    breakMinutes += 5
                                    updateTime()
                                }
                            } else {
                                if selectedMinutes < 120 {
                                    selectedMinutes += 5
                                    updateTime()
                                }
                            }
                        }) {
                            Image(systemName: "plus")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(isBreak ? .white : Color.themeCard)
                                .frame(width: 36, height: 36)
                                .background(isBreak ? Color.blue.opacity(0.8) : Color.themeGreen)
                                .clipShape(Circle())
                        }
                    }
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 20)
                .background(Color(red: 0.96, green: 0.93, blue: 0.86))
                .cornerRadius(30)
                .opacity(isRunning || isPaused ? 0.5 : 1.0)
                .disabled(isRunning || isPaused)
                
                HStack(spacing: 16) {
                    if isRunning || isPaused {
                        Button(action: {
                            skipTimer()
                        }) {
                            Text("Skip")
                                .font(.system(.headline, design: .rounded).weight(.bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(isBreak ? Color.blue.opacity(0.8) : Color.themeGreen)
                                .cornerRadius(20)
                                .animation(.easeInOut(duration: 0.3), value: isBreak)
                        }
                    } else {
                        Button(action: {
                            toggleTimer()
                        }) {
                            Text("Start")
                                .font(.system(.headline, design: .rounded).weight(.bold))
                                .foregroundColor(Color.themeCard)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(Color.themeGreen)
                                .cornerRadius(20)
                        }
                    }

                    Button(action: {
                        endTimer()
                    }) {
                        Text("End")
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.themeCard)
                            .cornerRadius(20)
                            .overlay(
                                RoundedRectangle(cornerRadius: 20)
                                    .stroke(Color.themeBorder, lineWidth: 2)
                            )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
                
                // 👇 今日累計專注時間顯示在這裡 👇
                Text("今日累計專注: \(Int(todayFocusSeconds / 60)) 分鐘")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))
                    .padding(.bottom, 20)
                
            }
        }
        .onReceive(timer) { _ in
            if isRunning && timeRemaining > 0 {
                timeRemaining -= 1
                // 👇 只有在「專注模式」時才累加時間 👇
                if !isBreak {
                    todayFocusSeconds += 1
                }
            } else if timeRemaining == 0 && isRunning {
                if !isBreak {
                    isBreak = true
                    timeRemaining = TimeInterval(breakMinutes * 60)
                    totalTime = TimeInterval(breakMinutes * 60)
                } else {
                    isBreak = false
                    updateTime()
                    isRunning = false
                }
            }
        }
        .onAppear {
            checkDailyReset() // 👈 檢查是否跨日
            if goal.estimatedMinutes > 0 {
                selectedMinutes = goal.estimatedMinutes
                updateTime()
            }
        }
    }
    
    // MARK: - Functions
    
    private func toggleTimer() {
        if isRunning {
            isRunning = false
            isPaused = true
        } else {
            if timeRemaining == 0 {
                timeRemaining = totalTime
            }
            isRunning = true
            isPaused = false
        }
    }
    
    private func skipTimer() {
        if !isBreak {
            isBreak = true
            timeRemaining = TimeInterval(breakMinutes * 60)
            totalTime = TimeInterval(breakMinutes * 60)
            if !isRunning && !isPaused {
                isRunning = true
            }
        }
        else {
            isBreak = false
            timeRemaining = TimeInterval(selectedMinutes * 60)
            totalTime = TimeInterval(selectedMinutes * 60)
            if !isRunning && !isPaused {
                isRunning = true
            }
        }
    }
    
    private func endTimer() {
        isRunning = false
        isPaused = false
        isBreak = false
        updateTime()
    }
    
    private func updateTime() {
        if !isBreak {
            totalTime = TimeInterval(selectedMinutes * 60)
            timeRemaining = totalTime
        } else {
            totalTime = TimeInterval(breakMinutes * 60)
            timeRemaining = totalTime
        }
    }
    
    private func formatTime(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
    
    // 👇 新增：檢查跨日重置 👇
    private func checkDailyReset() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let todayString = formatter.string(from: Date())
        
        if lastFocusDate != todayString {
            todayFocusSeconds = 0
            lastFocusDate = todayString
        }
    }
}

struct FocusView_Previews: PreviewProvider {
    static var previews: some View {
        FocusView(goal: Goal(
            title: "測試目標",
            estimatedMinutes: 25,
            startTime: Date(),
            endTime: Date().addingTimeInterval(1500),
            priority: .medium
        ))
    }
}
