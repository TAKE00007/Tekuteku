import SwiftUI
import ComposableArchitecture
import Observation

@Reducer
struct StepsHistoryChartFeature {
    @ObservableState
    struct State: Equatable {
        var hasLoaded = false
        
        let calendar: Calendar
        let locale: Locale
        let graphCategory: GraphCategory
        
        var sourceRecords: [ChartRecord] = []
        var chartRecords: [ChartRecord] = []
        var visibleChart: VisibleChartSummary

        var currentScrollPosition: Date = Date()
        var previousScrollPosition: Date?

        var selectedDate: Date?
        var selectedRecord: ChartRecord? {
            guard let selectedDate else { return nil }
            
            return chartRecords.first {
                $0.interval.start <= selectedDate && selectedDate < $0.interval.end
            }
        }
        var isLoadingOlderRecords = false
        var chartDataInterval: DateInterval?

        init(
            graphCategory: GraphCategory,
            calendar: Calendar = .current,
            locale: Locale = Locale(identifier: "ja_JP")
        ) {
            self.graphCategory = graphCategory
            self.calendar = calendar
            self.locale = locale
            self.visibleChart = VisibleChartSummary(
                chartRecords: [],
                interval: DateInterval(),
                calendar: calendar,
                locale: locale
            )
        }
    }
    
    struct ChartRecord: Identifiable, Equatable {
        let interval: DateInterval
        let steps: Double
        
        var id: Date {
            interval.start
        }
    }
    
    
    struct VisibleChartSummary: Equatable {
        let dateInterval: DateInterval
        let averageSteps: Double
        let maximumSteps: Double
        let calendar: Calendar
        let locale: Locale
        
        init(chartRecords: [ChartRecord], interval: DateInterval, calendar: Calendar, locale: Locale) {
            self.dateInterval = interval
            self.calendar = calendar
            self.locale = locale
            self.averageSteps = chartRecords.isEmpty ? 0.0 : chartRecords.reduce(0) { $0 + $1.steps } / Double(chartRecords.count)
            let defaultSteps: Double = 5000
            let rawMax = chartRecords.map(\.steps).max() ?? defaultSteps
            self.maximumSteps = max(defaultSteps, (rawMax / defaultSteps).rounded(.up) * defaultSteps)
        }
        
        func formattedDateRange() -> (startDate: String, endDate: String) {
            let startComponents = calendar.dateComponents([.year, .month], from: dateInterval.start)
            let endComponents = calendar.dateComponents([.year, .month], from: dateInterval.end)
            
            let isSameYear = startComponents.year == endComponents.year
            let isSameMonth = startComponents.month == endComponents.month
            
            let startDate = dateInterval.start.formatted(.dateTime
                .year()
                .month()
                .day()
                .locale(locale)
            )
            
            let endStyle: Date.FormatStyle = {
                if isSameYear && isSameMonth {
                    return .dateTime.day().locale(locale)
                } else if isSameYear {
                    return .dateTime.month().day().locale(locale)
                } else {
                    return .dateTime.year().month().day().locale(locale)
                }
            }()
            
            let displayEnd = calendar.date(
                byAdding: .day,
                value: -1,
                to: dateInterval.end
            ) ?? dateInterval.end
            let endDate = displayEnd.formatted(endStyle)
            
            return (startDate, endDate)
        }
        
    }
    
    struct PeriodLength: Equatable {
        let value: Int
        let component: Calendar.Component
    }

    enum GraphCategory {
        case week
        case month
        case halfYear
        case year
        
        var aggregationComponent: Calendar.Component {
            switch self {
            case .week, .month: return .day
            case .halfYear: return .weekOfYear
            case .year: return .month
            }
        }
        
        // ローカルで保持しておくサイズ（storeRecordsの大きさ）
        var cacheDuration: PeriodLength {
            switch self {
            case .week: return PeriodLength(value: -1, component: .year)
            case .month: return PeriodLength(value: -5, component: .year)
            case .halfYear: return PeriodLength(value: -20, component: .year)
            case .year: return PeriodLength(value: -20, component: .year)
            }
        }
        
        // windowサイズ
        var chartWindowDuration: PeriodLength {
            switch self {
            case .week: return PeriodLength(value: -3, component: .month)
            case .month: return PeriodLength(value: -6, component: .month)
            case .halfYear: return PeriodLength(value: -3, component: .year)
            case .year: return PeriodLength(value: -10, component: .year)
            }
        }
        
        // windowを移動させる量
        var shiftDuration: Int {
            switch self {
            case .week: return 1 // 月
            case .month: return 1 // 月
            case .halfYear: return 1 // 年
            case .year: return 5 // 年
            }
        }
        
        
        
        func dateInterval(containing date: Date, calendar: Calendar) -> DateInterval {
            switch self {
            case .week:
                let start = calendar.startOfDay(for: date)
                let end = calendar.date(
                    byAdding: .day,
                    value: 7,
                    to: start
                ) ?? start
                
                return DateInterval(start: start, end: end)
            case .month:
                let start = calendar.startOfDay(for: date)
                let end = calendar.date(byAdding: .month, value: 1, to: start) ?? start
                return DateInterval(start: start, end: end)
            case .halfYear:
                let start = calendar.startOfDay(for: date)
                let end = calendar.date(byAdding: .month, value: 6, to: start) ?? start
                return DateInterval(start: start, end: end)
            case .year:
                let start = calendar.startOfDay(for: date)
                let end = calendar.date(byAdding: .year, value: 1, to: start) ?? start
                return DateInterval(start: start, end: end)

            }
        }
        
        func initialScrollPosition(
            latestDate: Date,
            calendar: Calendar
        ) ->  Date {
            let latestDay = calendar.startOfDay(for: latestDate)
            
            switch self {
            case .week:
                return calendar.date(
                    byAdding: .day,
                    value: -6,
                    to: latestDay
                ) ?? latestDay
            case .month:
                return calendar.date(
                    byAdding: .day,
                    value: -29,
                    to: latestDay
                ) ?? latestDay
            case .halfYear:
                return calendar.date(
                    byAdding: .month,
                    value: -6,
                    to: latestDay
                ) ?? latestDay
            case .year:
                return calendar.date(
                    byAdding: .year,
                    value: -1,
                    to: latestDay
                ) ?? latestDay

            }
        }
        
        // TODO: リネーム, 最初のchartRecordsの範囲を決める
        func initialChartInterval(endingAt latestDate: Date, calendar: Calendar) -> DateInterval {
            let end = calendar.date(
                byAdding: .day,
                value: 1,
                to: calendar.startOfDay(for: latestDate)
            ) ?? latestDate
            
            let start = calendar.date(
                byAdding: self.chartWindowDuration.component, // TODO: 改善の余地があれば整える
                value: self.chartWindowDuration.value,
                to: end
            ) ?? end
            
            return DateInterval(start: start, end: end)
        }

    }
    
    enum Direction {
        case left
        case right
    }
    
    enum Action: BindableAction {
        case binding(BindingAction<State>)
        
        case task
        case updateVisibleSummary
        case selectionCleared
        case scrollingSettled
        case loadOlderChartRecords
        case shiftWindow(Direction)
    }

    @Dependency(\.continuousClock) var clock
    
    private nonisolated enum CancelID: Hashable, Sendable {
        case updateVisibleSummary
    }

    var body: some Reducer<State, Action> {
        BindingReducer()
        
        Reduce { state, action in
            switch action {
            case .binding(\.currentScrollPosition):
                return .run { send in
                    try await clock.sleep(for: .milliseconds(150)) // TODO: 後で調整する
                    await send(.scrollingSettled)
                }
                .cancellable(
                    id: CancelID.updateVisibleSummary,
                    cancelInFlight: true
                )
            case .binding(\.selectedDate):
                return .none
            case .binding:
                return .none
            case .task:
                guard !state.hasLoaded else { return .none }
                defer { state.hasLoaded = true }
                state.sourceRecords = makeChartRecords(
                    from: MockStepsHistoryData.oneYear,
                    category: state.graphCategory,
                    calendar: state.calendar
                ) // TODO: HealthKitから読み込む
                
                guard let latestDate = state.sourceRecords.map(\.interval.end).max() else {
                    state.chartRecords = []
                    return .none
                }
                
                let chartInterval = state.graphCategory.initialChartInterval(endingAt: latestDate, calendar: state.calendar)
                
                state.chartDataInterval = chartInterval
                
                // TODO: 年・半年の時はデータが存在しない可能性があるので、0歩で穴埋めする必要がある
                state.chartRecords = state.sourceRecords.filter { record in
                    record.interval.intersects(chartInterval)
                }
                
                state.currentScrollPosition = state.graphCategory.initialScrollPosition(
                    latestDate: latestDate,
                    calendar: state.calendar
                )
                
                updateVisibleChart(&state)
                return .none
            case .updateVisibleSummary:
                updateVisibleChart(&state)
                return .none
            case .scrollingSettled:
                updateVisibleChart(&state)
                let currentPosition = state.currentScrollPosition
                defer { state.previousScrollPosition = currentPosition} // スクロールが終わった後に今の位置を保存
                
                guard
                    let previousPosition = state.previousScrollPosition,
                    let currentInterval = state.chartDataInterval
                        else {
                    return .none
                }
                
                
                let midpoint = currentInterval.start.addingTimeInterval(
                    currentInterval.duration / 2
                )
                
                if previousPosition < midpoint && currentPosition >= midpoint {
                    return .send(.shiftWindow(.right))
                }
                
                
                if previousPosition > midpoint && currentPosition <= midpoint {
                    return .send(.shiftWindow(.left))
                }
                
                return .none
            case .shiftWindow(let direction):
                // sortRecordsからchartRecordsに代入する
                switch direction {
                case .left: print("left")
                case .right: print("right")
                }
                
                return .none
            case .loadOlderChartRecords:
                guard !state.isLoadingOlderRecords,
                      let currentInterval = state.chartDataInterval
                else {
                    return .none
                }
                
                state.isLoadingOlderRecords = true
                defer { state.isLoadingOlderRecords = false }
                
                let requestedStart = state.calendar.date(
                    byAdding: .day,
                    value: -100,
                    to: currentInterval.start
                ) ?? currentInterval.start
                
                let earliestRecordData = state.sourceRecords.map(\.interval.start).min() ?? requestedStart
                let newStart = max(requestedStart, earliestRecordData)
                let newInterval = DateInterval(start: newStart, end: currentInterval.end)
                // TODO: 年・半年の時はデータが存在しない可能性があるので、0歩で穴埋めする必要がある
                state.chartRecords = state.sourceRecords.filter { record in
                    record.interval.intersects(newInterval)
                }
                return .none
            case .selectionCleared:
                state.selectedDate = nil
                return .none
            }
        }
    }
    
    // 画面上に表示されているグラフを識別する
    private func updateVisibleChart(_ state: inout State) {
        let interval = state.graphCategory.dateInterval(
            containing: state.currentScrollPosition,
            calendar: state.calendar
        )
        let visibleRecords = state.chartRecords.filter { record in
            record.interval.start < interval.end && interval.start < record.interval.end
        }
        
        state.visibleChart = VisibleChartSummary(
            chartRecords: visibleRecords,
            interval: interval,
            calendar: state.calendar,
            locale: state.locale
        )
    }
    
    private func makeChartRecords(
        from dailyRecords: [DailyRecord],
        category: GraphCategory,
        calendar: Calendar
    ) -> [ChartRecord] {
        let component = category.aggregationComponent
        
        let groupedRecords = Dictionary(grouping: dailyRecords) { record in
            calendar.dateInterval(
                of: component,
                for: record.date
            )?.start ?? calendar.startOfDay(for: record.date)
        }
        
        return groupedRecords
            .compactMap { periodStart, records in
                guard let interval = calendar.dateInterval(
                    of: component,
                    for: periodStart
                ) else {
                    return nil
                }
                return ChartRecord(
                    interval: interval,
                    steps: records.reduce(0) {
                        $0 + $1.value
                    }
                )
            }
            .sorted {
                $0.interval.start < $1.interval.start
            }
    }
    
    private func makeVisibleChartRecords(
        from dailyRecords: [DailyRecord],
        category: GraphCategory,
        chartInterval: DateInterval,
        calendar: Calendar
    ) -> [ChartRecord] {
        let allChartRecords = makeChartRecords(
            from: dailyRecords,
            category: category,
            calendar: calendar
        )
        
        return allChartRecords.filter { record in
            record.interval.intersects(chartInterval)
        }
        
    }
    
    private func shouldLoadOlderRecords(state: State) -> Bool {
        guard
            !state.isLoadingOlderRecords,
            let currentInterval = state.chartDataInterval,
            let thresholdDate = state.calendar.date(
                byAdding: .day,
                value: 30,
                to: currentInterval.start
            ),
            let earliestRecordDate = state.sourceRecords.map(\.interval.start).min()
        else {
            return false
        }
        
        let hasOlderRecords = earliestRecordDate < currentInterval.start
        
        return hasOlderRecords && state.currentScrollPosition <= thresholdDate
    }
}

//extension Array where Element == 
