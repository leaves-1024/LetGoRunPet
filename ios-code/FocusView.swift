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
    /// 這一輪已經結算過多少秒（離開頁面時先結算一次，回來後只補記剩下的部分）
    @State private var settledOffset: Double = 0
    /// 這一輪「真正開始」的時間：暫停跨日時用它當日期分桶，避免算到恢復那天
    @State private var sessionStartedAt: Date?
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
    
    init(goal: Goal = Goal(title: L10n.string("專注計時"), estimatedMinutes: 25, startTime: Date(), endTime: Date().addingTimeInterval(25*60), priority: .medium),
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
                                noiseControls
                                durationArea
                                actionButtonsView
                            }.padding(.vertical, 20)
                        }.frame(width: geo.size.width * 0.45)
                    }.padding(.horizontal, 30)
                } else {
                    VStack(spacing: 24) {
                        headerText
                        noiseControls
                        Spacer()
                        clockView(size: 270)
                        Spacer()
                        durationArea
                        actionButtonsView
                    }.padding(.bottom, 28)
                }
                
                if showCompletionOverlay {
                    Color.black.opacity(0.4).ignoresSafeArea()
                    VStack(spacing: 16) {
                        Image(systemName: "star.circle.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.yellow)
                        Text(lastAwardedExp > 0 ? L10n.format("專注完成 +%@ exp", "\(lastAwardedExp)") : L10n.string("專注完成（未達計分條件或今日額度已滿，不計經驗）"))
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
                // 從目標列進來（goalID != nil）才沿用目標設定的長度；
                // Tab 裡的預設專注要用「上次選的長度」，否則 lastFocusMinutes 永遠讀不到。
                if goalID != nil, goal.estimatedMinutes > 0 {
                    selectedMinutes = goal.estimatedMinutes
                } else {
                    selectedMinutes = lastFocusMinutes
                }
                updateTime()
                #if DEBUG
                // 截图用：`-startBreak` 直接从「休息」模式打开
                if ProcessInfo.processInfo.arguments.contains("-startBreak") {
                    isBreak = true
                    totalTime = TimeInterval(breakMinutes * 60)
                    timeRemaining = totalTime
                }
                // 截图用：`-startRunning` 启动即开始跑倒计时（看控件隐藏后的样子）
                if ProcessInfo.processInfo.arguments.contains("-startRunning") {
                    toggleTimer()
                }
                #endif
                isInitialized = true
            }
        }
        .onDisappear {
            // 離開頁面（返回 / 切 Tab）：先結算走得夠久的專注，資料才不會消失。
            // 結算後把 session 重新打開並記下已結算的秒數（settledOffset），
            // 這樣切 Tab 回來繼續計時時，只會記錄「還沒算過」的那一段，不會重複發經驗。
            if sessionOpen, !isBreak, isRunning || isPaused {
                settleSession(reason: .killed)
                sessionOpen = true
                sessionStartedAt = Date()
            }
            noise.stop()
        }
    }
    
    /// 只有播放中才出現：音量 + 定時停止。
    @ViewBuilder
    private var noiseControls: some View {
        if noise.isPlaying {
            HStack(spacing: 10) {
                Image(systemName: "speaker.wave.1.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color.themeText.opacity(0.55))

                Slider(value: Binding(
                    get: { Double(noise.volume) },
                    set: { noise.setVolume(Float($0)) }
                ), in: 0...1)
                .tint(Color.themeGreen)

                Menu {
                    Button(L10n.string("不自動停止")) { noise.setSleepTimer(nil) }
                    ForEach([15, 30, 45, 60], id: \.self) { minutes in
                        Button(L10n.format("%lld 分鐘後停止", minutes)) {
                            noise.setSleepTimer(minutes)
                        }
                    }
                } label: {
                    Text(noise.sleepTimerLabel)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.7))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.themeCard)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.themeBorder, lineWidth: 1))
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private var headerText: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.string("專注"))
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Spacer(minLength: 0)

                Menu {
                    ForEach(WhiteNoiseKind.allCases) { option in
                        Button {
                            noise.toggle(option)
                        } label: {
                            if noise.isActive(option) {
                                Label(option.title, systemImage: "checkmark")
                            } else {
                                Label(option.title, systemImage: option.symbolName)
                            }
                        }
                    }

                    if noise.isPlaying {
                        Divider()
                        Button(role: .destructive) {
                            noise.stop()
                        } label: {
                            Label(L10n.string("停止播放"), systemImage: "stop.fill")
                        }
                    }
                } label: {
                    Image(systemName: noise.isPlaying ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color.themeText.opacity(0.7))
                        .frame(width: 36, height: 36)
                        .background(Color.themeCard)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.themeBorder, lineWidth: 1.5))
                }
                .accessibilityLabel(noise.isPlaying ? L10n.string("停止播放") : L10n.string("白噪音"))
            }

            Text(L10n.format("目標：%@ · 預計 %lld 分鐘", goal.title, selectedMinutes))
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
                .trim(from: 0, to: totalTime > 0 ? CGFloat(min(max(timeRemaining / totalTime, 0), 1)) : 1)
                .stroke(isBreak ? Color.blue.opacity(0.8) : Color.themeGreen, style: StrokeStyle(lineWidth: 30, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(nil, value: timeRemaining)
            VStack(spacing: 8) {
                Text(formatTime(timeRemaining))
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundColor(isBreak ? Color(red: 0.2, green: 0.4, blue: 0.6) : Color.themeText)
                Text(isBreak ? L10n.string("休息時間") : L10n.string("專注時間"))
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))
            }
        }.frame(width: size, height: size)
    }

    /// 只有「还没开始」时才显示时长控件：先选这一轮是专注还是休息，再选长度。
    /// 一旦开始（专注或休息都算），整块隐藏 —— 底部留给宠物跑动。
    @ViewBuilder
    private var durationArea: some View {
        if !isRunning && !isPaused {
            VStack(spacing: 10) {
                modePicker

                if isBreak {
                    breakLengthControl
                } else {
                    controlsView
                }
            }
        }
    }

    /// 开头选「专注 / 休息」：默认专注，选休息就按休息长度倒计时。
    private var modePicker: some View {
        HStack(spacing: 4) {
            modeButton(L10n.string("專注"), isOn: !isBreak) { switchMode(toBreak: false) }
            modeButton(L10n.string("休息"), isOn: isBreak) { switchMode(toBreak: true) }
        }
        .padding(4)
        .background(Color.themeCard.opacity(0.55))
        .clipShape(Capsule())
    }

    private func modeButton(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(isOn ? .white : Color.themeText.opacity(0.65))
                .padding(.horizontal, 18)
                .padding(.vertical, 7)
                .background(isOn ? Color.themeGreen : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func switchMode(toBreak: Bool) {
        guard !isRunning, !isPaused, isBreak != toBreak else { return }
        isBreak = toBreak
        if toBreak { sessionOpen = false }
        totalTime = TimeInterval((toBreak ? breakMinutes : selectedMinutes) * 60)
        timeRemaining = totalTime
        settledOffset = 0
    }

    /// 休息时长：5 / 10 / 15 / 20 分钟，只在休息还没开始时可选。
    private var breakLengthControl: some View {
        HStack(spacing: 8) {
            ForEach([5, 10, 15, 20], id: \.self) { minutes in
                Button {
                    applyBreakLength(minutes)
                } label: {
                    Text(L10n.format("%@ 分鐘", "\(minutes)"))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(breakMinutes == minutes ? .white : Color.themeText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(breakMinutes == minutes ? Color.themeGreen : Color.white.opacity(0.55))
                        .cornerRadius(13)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .background(Color(red: 0.96, green: 0.93, blue: 0.86))
        .cornerRadius(24)
    }

    private func applyBreakLength(_ minutes: Int) {
        breakMinutes = minutes
        totalTime = TimeInterval(minutes * 60)
        timeRemaining = totalTime
        settledOffset = 0
        if isRunning {
            targetEndTime = Date().addingTimeInterval(timeRemaining)
        }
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
                
                Text(L10n.format("%@ 分鐘", "\(isBreak ? breakMinutes : selectedMinutes)"))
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
                        Text(isPaused ? L10n.string("繼續") : L10n.string("暫停"))
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundColor(.white).frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(isBreak ? Color.blue.opacity(0.8) : Color.themeGreen).cornerRadius(20)
                    }
                } else {
                    Button(action: { toggleTimer() }) {
                        Text(L10n.string("開始")).font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeCard).frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(Color.themeGreen).cornerRadius(20)
                    }
                }
                Button(action: { endTimer() }) {
                    Text(L10n.string("結束")).font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText).frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(Color.themeCard).cornerRadius(20)
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.themeBorder, lineWidth: 2))
                }
            }

            if isRunning || isPaused {
                Button(action: { skipTimer() }) {
                    Text(L10n.string("跳過"))
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText.opacity(0.55))
                }
            }
        }.padding(.horizontal, 20)
    }

    private func toggleTimer() {
        if isRunning {
            // 先把當下剩餘秒數寫回 timeRemaining，再停掉 deadline；
            // 否則 Continue 會從「上一次 tick 的殘值」重算，每次暫停多算最多 1 秒，
            // 剛開始不到 1 秒就暫停時更會退回整個 totalTime。
            if let targetEndTime = targetEndTime {
                timeRemaining = max(0, targetEndTime.timeIntervalSinceNow)
            }
            isRunning = false; isPaused = true; targetEndTime = nil
            noise.stop()
        } else {
            if timeRemaining <= 0 {
                timeRemaining = totalTime
                settledOffset = 0
                lastAwardedExp = 0
            }
            isRunning = true; isPaused = false
            targetEndTime = Date().addingTimeInterval(timeRemaining)
            if !isBreak {
                sessionOpen = true
                if sessionStartedAt == nil { sessionStartedAt = Date() }
            }
        }
    }
    
    private func handleTimerEnd() {
        if !isBreak {
            settleSession(reason: .completed)
            noise.stop()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            LocalNotifier.shared.notifyFocusFinished(minutes: selectedMinutes)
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
            noise.stop()
        } else {
            isBreak = false; timeRemaining = TimeInterval(selectedMinutes * 60); totalTime = timeRemaining
            // 跳過休息 → 新的專注 segment 必須重新開 session，否則整段不結算。
            // 新的 segment 從 0 開始算，已結算秒數要歸零。
            if isRunning {
                sessionOpen = true; settledOffset = 0; lastAwardedExp = 0
                sessionStartedAt = Date()
            }
        }
        if isRunning { targetEndTime = Date().addingTimeInterval(timeRemaining) }
    }
    
    private func endTimer() {
        settleSession(reason: .manual)
        noise.stop()
        isRunning = false; isPaused = false; isBreak = false; targetEndTime = nil; updateTime()
    }
    
    /// 结算是按「倒计时实际走过的秒数」算真实时长（暂停不累计），
    /// 所以后台挂起、锁屏、来回切 App 都不会丢时长，也不会多算。
    private func settleSession(reason: EndReason) {
        guard sessionOpen, !isBreak else { sessionOpen = false; return }
        // 真正要記的秒數 = 這一輪總共走了多少 − 之前已經結算過的部分。
        let consumed = max(0, totalTime - timeRemaining)
        let elapsed = max(0, consumed - settledOffset)
        sessionOpen = false
        settledOffset = consumed
        // 太短（<10 秒）視為誤觸，不寫紀錄；10 秒以上照樣寫，
        // 前 5 分鐘不計經驗由 ExpRules 決定，這裡不應該把整場丟掉。
        guard elapsed >= 10 else { return }
        // 背景/鎖屏期間倒數已經結束時，用原本的截止時間當結束點；
        // 直接 Date() 會把整場專注記到「回到前景」那一刻（跨日、吃錯每日額度）。
        let end = targetEndTime.map { min(Date(), $0) } ?? Date()
        // 這一場的起點：優先用作業中的 sessionStartedAt（暫停不累計時間，但日期要算在開始那天）
        let start = sessionStartedAt ?? end.addingTimeInterval(-elapsed)
        sessionStartedAt = nil
        lastAwardedExp += store.settleFocusSession(startedAt: start,
                                                   endedAt: start.addingTimeInterval(elapsed),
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
        // 換長度 / 新一輪都要重新起算，否則 settledOffset 會沿用上一輪的已結算秒數。
        settledOffset = 0
    }
    
    private func formatTime(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60; let seconds = Int(time) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
    
}
