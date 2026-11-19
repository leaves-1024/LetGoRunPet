import SwiftUI
import Combine
import UIKit

struct FocusView: View {
    var goal: Goal
    /// 从目标行发起的专注会带上目标 id，用于「兑现」统计；Tab 里的默认专注为 nil
    var goalID: UUID?

    @EnvironmentObject var store: AppStore
    @StateObject private var noise = WhiteNoisePlayer()

    /// 当前这场专注是否已经开过（防止重复结算）
    @State private var sessionOpen = false
    /// 本场实际获得的经验（完成弹窗显示用）
    @State private var lastAwardedExp = 0
    
    @State private var timeRemaining: Double = 0
    @State private var totalTime: Double = 0
    @State private var isRunning: Bool = false
    @State private var isPaused: Bool = false
    @State private var selectedMinutes: Int = 25
    @State private var isBreak: Bool = false
    @State private var breakMinutes: Int = 5
    
    @AppStorage("lastFocusMinutes") private var lastFocusMinutes: Int = 25
    
    @State private var showCompletionOverlay = false
    @State private var targetEndTime: Date? = nil
    @State private var isInitialized: Bool = false
    
    @Environment(\.scenePhase) private var scenePhase
    
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    
    init(goal: Goal = Goal(title: "專注計時", estimatedMinutes: 25, startTime: Date(), endTime: Date().addingTimeInterval(25*60), priority: .medium),
         goalID: UUID? = nil) {
        self.goal = goal
        self.goalID = goalID
    }
    
    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            
            ZStack {
                (isBreak ? Color(red: 0.90, green: 0.95, blue: 1.0) : Color.themeBg)
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.5), value: isBreak)

                if isLandscape {
                    HStack(spacing: 30) {
                        clockView(size: min(geo.size.height * 0.8, 320)).frame(maxWidth: .infinity)
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 20) {
                                headerText
                                controlsView
                                actionButtonsView
                                statsView
                            }.padding(.vertical, 20)
                        }.frame(width: geo.size.width * 0.45)
                    }.padding(.horizontal, 30)
                } else {
                    VStack(spacing: 24) {
                        headerText
                        Spacer()
                        clockView(size: 270)
                        Spacer()
                        controlsView
                        actionButtonsView
                        statsView
                    }.padding(.bottom, 28)
                }
                
                if showCompletionOverlay {
                    Color.black.opacity(0.4).ignoresSafeArea()
                    VStack(spacing: 16) {
                        Image(systemName: "star.circle.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.yellow)
                        Text(lastAwardedExp > 0 ? "專注完成 +\(lastAwardedExp) exp" : "專注完成（不足 6 分鐘，不計經驗）")
                            .font(.title2.bold())
                            .foregroundColor(.white)
                    }
                    .padding(30)
                    .background(.ultraThinMaterial)
                    .cornerRadius(20)
                    .transition(.scale.combined(with: .opacity))
                    .zIndex(1)
                }
            }
        }
        .onReceive(timer) { _ in
            if isRunning, let targetEndTime = targetEndTime {
                let remaining = targetEndTime.timeIntervalSinceNow
                if remaining > 0 {
                    timeRemaining = remaining
                } else {
                    timeRemaining = 0
                    handleTimerEnd()
                }
            }
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active, isRunning, let targetEndTime = targetEndTime {
                let remaining = targetEndTime.timeIntervalSinceNow
                if remaining > 0 { timeRemaining = remaining } else { timeRemaining = 0; handleTimerEnd() }
            }
        }
        .onAppear {
            if !isInitialized {
                if goal.estimatedMinutes > 0 {
                    selectedMinutes = goal.estimatedMinutes
                } else {
                    selectedMinutes = lastFocusMinutes
                }
                updateTime()
                isInitialized = true
            }
        }
        .onDisappear {
            noise.stop()
        }
    }
    
    private var headerText: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Focus")
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Spacer(minLength: 0)

                Button(action: { noise.toggle() }) {
                    Image(systemName: noise.isPlaying ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color.themeText.opacity(0.7))
                        .frame(width: 36, height: 36)
                        .background(Color.themeCard)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.themeBorder, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(noise.isPlaying ? "Turn off white noise" : "Turn on white noise")
            }

            Text(L10n.format("目標：%@ · 預計 %lld 分鐘", goal.title, goal.estimatedMinutes))
                .font(.subheadline)
                .foregroundColor(Color.themeText.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }
    
    private func clockView(size: CGFloat) -> some View {
        ZStack {
            Circle().stroke(Color.themeBorder.opacity(0.35), lineWidth: 30)
            Circle()
                .trim(from: 0, to: CGFloat(timeRemaining / totalTime))
                .stroke(isBreak ? Color.blue.opacity(0.8) : Color.themeGreen, style: StrokeStyle(lineWidth: 30, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(nil, value: timeRemaining)
            VStack(spacing: 8) {
                Text(formatTime(timeRemaining))
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundColor(isBreak ? Color(red: 0.2, green: 0.4, blue: 0.6) : Color.themeText)
                Text(isBreak ? "Break Time" : "Focus Time")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))
            }
        }.frame(width: size, height: size)
    }

    private var controlsView: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ForEach([25, 45, 60], id: \.self) { min in
                    Button(action: {
                        selectedMinutes = min
                        lastFocusMinutes = min
                        updateTime()
                    }) {
                        Text("\(min)")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(selectedMinutes == min && !isBreak ? .white : Color.themeText)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(selectedMinutes == min && !isBreak ? Color.themeGreen : Color.white.opacity(0.5))
                            .cornerRadius(15)
                    }
                }
            }
            .padding(.bottom, 4)
            
            HStack(spacing: 20) {
                Button(action: {
                    if isBreak {
                        if breakMinutes > 5 { breakMinutes -= 5; updateTime() }
                    } else {
                        if selectedMinutes > 5 { selectedMinutes -= 5; lastFocusMinutes = selectedMinutes; updateTime() }
                    }
                }) {
                    Image(systemName: "minus").font(.system(size: 18, weight: .bold))
                        .foregroundColor(Color.themeText)
                        .frame(width: 36, height: 36)
                        .background(Color.themeBorder.opacity(0.5)).clipShape(Circle())
                }
                
                Text("\(isBreak ? breakMinutes : selectedMinutes) Mins")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText).frame(width: 80)
                
                Button(action: {
                    if isBreak {
                        if breakMinutes < 60 { breakMinutes += 5; updateTime() }
                    } else {
                        if selectedMinutes < 120 { selectedMinutes += 5; lastFocusMinutes = selectedMinutes; updateTime() }
                    }
                }) {
                    Image(systemName: "plus").font(.system(size: 18, weight: .bold))
                        .foregroundColor(isBreak ? .white : Color.themeCard)
                        .frame(width: 36, height: 36)
                        .background(isBreak ? Color.blue.opacity(0.8) : Color.themeGreen).clipShape(Circle())
                }
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 20)
        .background(Color(red: 0.96, green: 0.93, blue: 0.86)).cornerRadius(30)
        .opacity(isRunning || isPaused ? 0.5 : 1.0).disabled(isRunning || isPaused)
    }

    private var actionButtonsView: some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) {
                if isRunning || isPaused {
                    Button(action: { toggleTimer() }) {
                        Text(isPaused ? "Resume" : "Pause")
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundColor(.white).frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(isBreak ? Color.blue.opacity(0.8) : Color.themeGreen).cornerRadius(20)
                    }
                } else {
                    Button(action: { toggleTimer() }) {
                        Text("Start").font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeCard).frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(Color.themeGreen).cornerRadius(20)
                    }
                }
                Button(action: { endTimer() }) {
                    Text("End").font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText).frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(Color.themeCard).cornerRadius(20)
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.themeBorder, lineWidth: 2))
                }
            }

            if isRunning || isPaused {
                Button(action: { skipTimer() }) {
                    Text("Skip")
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText.opacity(0.55))
                }
            }
        }.padding(.horizontal, 20)
    }

    private var statsView: some View {
        HStack(spacing: 12) {
            Text(L10n.format("今日累計專注: %lld 分鐘", store.exp.todayRealMinutes))
            Text("|").foregroundColor(Color.themeText.opacity(0.3))
            Text(L10n.format("今日完成目標: %lld 個", todayCompletedGoals))
        }
        .font(.system(size: 14, weight: .medium, design: .rounded))
        .foregroundColor(Color.themeText.opacity(0.6)).padding(.bottom, 20)
    }
    
    @AppStorage("todayCompletedGoals") private var todayCompletedGoals: Int = 0
    
    private func toggleTimer() {
        if isRunning {
            isRunning = false; isPaused = true; targetEndTime = nil
        } else {
            if timeRemaining <= 0 { timeRemaining = totalTime }
            isRunning = true; isPaused = false
            targetEndTime = Date().addingTimeInterval(timeRemaining)
            if !isBreak { sessionOpen = true }
        }
    }
    
    private func handleTimerEnd() {
        if !isBreak {
            settleSession(reason: .completed)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation { showCompletionOverlay = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                withAnimation { showCompletionOverlay = false }
            }
            
            isBreak = true
            timeRemaining = TimeInterval(breakMinutes * 60)
            totalTime = timeRemaining
            targetEndTime = Date().addingTimeInterval(timeRemaining)
        } else {
            isBreak = false
            updateTime()
            isRunning = false
            isPaused = false
            targetEndTime = nil
        }
    }
    
    private func skipTimer() {
        settleSession(reason: .skipped)
        if !isBreak {
            isBreak = true; timeRemaining = TimeInterval(breakMinutes * 60); totalTime = timeRemaining
        } else {
            isBreak = false; timeRemaining = TimeInterval(selectedMinutes * 60); totalTime = timeRemaining
            // 跳過休息 → 新的專注 segment 必須重新開 session，否則整段不結算。
            if isRunning { sessionOpen = true }
        }
        if isRunning { targetEndTime = Date().addingTimeInterval(timeRemaining) }
    }
    
    private func endTimer() {
        settleSession(reason: .manual)
        isRunning = false; isPaused = false; isBreak = false; targetEndTime = nil; updateTime()
    }
    
    /// 结算是按「倒计时实际走过的秒数」算真实时长（暂停不累计），
    /// 所以后台挂起、锁屏、来回切 App 都不会丢时长，也不会多算。
    private func settleSession(reason: EndReason) {
        guard sessionOpen, !isBreak else { sessionOpen = false; return }
        let elapsed = max(0, totalTime - timeRemaining)
        sessionOpen = false
        guard elapsed >= 60 else { return }
        let end = Date()
        lastAwardedExp = store.settleFocusSession(startedAt: end.addingTimeInterval(-elapsed),
                                                 endedAt: end,
                                                 kind: .focus,
                                                 endReason: reason,
                                                 goalID: goalID)
    }

    private func updateTime() {
        if !isBreak {
            totalTime = TimeInterval(selectedMinutes * 60); timeRemaining = totalTime
        } else {
            totalTime = TimeInterval(breakMinutes * 60); timeRemaining = totalTime
        }
    }
    
    private func formatTime(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60; let seconds = Int(time) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
    
}
