import Foundation

public enum UserCareReminder: CaseIterable, Equatable, Sendable {
    case rest
    case water
    case walk
    case eyes
    case blink
    case eyeDrops
    case wrists
    case window
    case relaxFace
    case praise
    case morning
    case breakfast
    case lunch
    case nap
    case afternoon
    case dinner
    case evening
    case bedtime
    case tomorrow
    case posture
    case stretch
    case breathe
    case focusCompleted
    case restCompleted
    case noteCreated
    case noteUpdated

    public func localizationKey(petEnabled: Bool) -> String {
        localizationKeys(petEnabled: petEnabled)[0]
    }

    public func localizationKeys(petEnabled: Bool) -> [String] {
        switch (self, petEnabled) {
        case (.rest, false): [
                "忙了一阵了，歇一会儿吧。",
                "手头的事先放一放，给自己几分钟空档吧。",
                "专注了挺久，歇一口气再接着干吧。",
                "暂停一下也没关系，休息后再回来吧。",
            ]
        case (.rest, true): [
                "人，忙了一阵了，陪我歇一会儿吧。",
                "人，先别忙啦，陪我发会儿呆吧。",
                "人，辛苦这么久了，靠过来歇歇吧。",
                "人，歇一歇也很好呀，我在这里等你回来。",
            ]
        case (.water, false): [
                "喝口水吧，慢慢来。",
                "顺手补点水，别等口渴了才想起来哦。",
                "杯子空了吗？去接杯温水润润喉吧。",
                "给自己倒杯水，顺便让双手休息一下吧。",
            ]
        case (.water, true): [
                "人，喝口水吧，我等你。",
                "人，该补充水分啦，去倒杯水吧。",
                "人，喝口温水润润嗓子，我在这儿守着。",
                "人，去接杯水吧，回来我们再慢慢忙。",
            ]
        case (.walk, false): [
                "起来走走，伸展一下身体吧。",
                "久坐容易僵硬，起身溜达两步吧。",
                "离开椅子活动几步，让腿脚松快一下吧。",
                "去房间另一头走一趟，回来再继续吧。",
            ]
        case (.walk, true): [
                "人，起来走走，带我转一圈吧。",
                "人，坐太久啦，起来晃悠两步好不好？",
                "人，站起来走两步吧，别一直黏在椅子上。",
                "人，陪我绕屋子走一圈，再回来忙吧。",
            ]
        case (.eyes, false): [
                "看看远处，让眼睛放松一下吧。",
                "把视线从屏幕挪开，望望远处二十秒吧。",
                "闭上眼缓几秒，让酸胀的眼睛歇一歇。",
            ]
        case (.eyes, true): [
                "人，看看远处，也看看我吧。",
                "人，别一直盯着屏幕啦，望望远处歇歇眼。",
                "人，闭上眼睛歇几秒吧，我替你看着屏幕。",
            ]
        case (.blink, false): [
                "轻轻眨眨眼，让眼睛歇一会儿吧。",
                "盯屏太久容易眼干，多眨几下眼睛吧。",
            ]
        case (.blink, true): [
                "人，轻轻眨眨眼，陪我放松一下吧。",
                "人，记得眨眨眼呀，眼睛亮亮的才舒服。",
            ]
        case (.eyeDrops, false): [
                "有在用眼药水的话，记得按医嘱使用哦。",
                "如果医生有开护眼滴液，别忘了按时使用。",
            ]
        case (.eyeDrops, true): [
                "人，有在用眼药水的话，记得按医嘱使用哦。",
                "人，如果有按医嘱用的眼药水，别忘了点哦。",
            ]
        case (.wrists, false): [
                "活动一下手腕和手指，别一直绷着呀。",
                "敲字辛苦了，甩甩手放松一下掌心吧。",
            ]
        case (.wrists, true): [
                "人，转转手腕和手指，歇一下爪子吧。",
                "人，手腕辛苦啦，和我一起抖抖手放松吧。",
            ]
        case (.window, false): [
                "望望窗外，换一换眼前的风景吧。",
                "抬头看看屋外的光线，让思绪透透气吧。",
            ]
        case (.window, true): [
                "人，看看窗外吧，告诉我外面天气怎么样。",
                "人，陪我看看窗外吧，让脑子也透透气。",
            ]
        case (.relaxFace, false): [
                "松开紧锁的眉头和下巴，轻轻吐口气吧。",
                "放松咬紧的牙关，让脸颊也柔和下来吧。",
            ]
        case (.relaxFace, true): [
                "人，眉头别皱着啦，松开一点会更轻松。",
                "人，牙关松一松呀，现在不用这么紧张。",
            ]
        case (.praise, false): [
                "已经在稳稳推进了，给自己一点肯定吧。",
                "不用急着一次做完，现在的节奏刚刚好。",
                "暂时没想明白也没关系，给自己一点时间。",
            ]
        case (.praise, true): [
                "人，你已经做得很棒啦，慢慢来就好。",
                "人，今天也很努力呀，我一直陪着你。",
                "人，卡住了也没关系，我陪你慢慢想。",
            ]
        case (.morning, false): [
                "新的一天慢慢开始，先喝杯温水吧。",
                "上午节奏稳稳的，也别忘了偶尔歇口气。",
            ]
        case (.morning, true): [
                "人，早安呀，新的一天我继续陪着你。",
                "人，上午好呀，慢慢热身，不用太着急。",
            ]
        case (.breakfast, false): [
                "忙起来之前，记得先吃点早饭垫垫肚子。",
                "一份热乎的早餐，会让一上午都更有力气。",
            ]
        case (.breakfast, true): [
                "人，吃早饭了吗？先填饱肚子再忙吧。",
                "人，别空着肚子干活呀，快去吃点早餐吧。",
            ]
        case (.lunch, false): [
                "到午间了，记得吃饭，也休息一会儿。",
                "中午啦，先好好吃顿饭，工作等会儿再继续。",
            ]
        case (.lunch, true): [
                "人，到午间了，吃点东西，陪我歇一会儿吧。",
                "人，肚子饿了吧，快去吃顿好吃的午饭吧。",
            ]
        case (.nap, false): [
                "午间小憩一会儿，下午再慢慢忙吧。",
                "饭后闭目养神十来分钟，下午会更有精神。",
            ]
        case (.nap, true): [
                "人，陪我午睡一小会儿，下午再忙吧。",
                "人，午饭后困困的吧，眯一会儿再起来。",
            ]
        case (.afternoon, false): [
                "下午容易犯困，喝杯水或伸个懒腰提提神吧。",
                "午后时光慢慢走，不慌不忙把节奏稳住。",
            ]
        case (.afternoon, true): [
                "人，下午茶时间到啦，和我一起充个电吧。",
                "人，下午有点困了吧，站起来晃两下清醒一下。",
            ]
        case (.dinner, false): [
                "到傍晚了，别忘了好好吃顿晚饭。",
                "忙完这一小段，就去吃晚饭补充能量吧。",
            ]
        case (.dinner, true): [
                "人，天快黑啦，快去吃顿热乎的晚饭吧。",
                "人，晚饭时间到啦，别让自己饿着呀。",
            ]
        case (.evening, false): [
                "天色暗下来了，屏幕光线调柔和一点吧。",
                "夜幕降临了，给今天的工作留个温柔的收尾吧。",
            ]
        case (.evening, true): [
                "人，忙了一天辛苦啦，晚上放慢一点节奏吧。",
                "人，晚上好呀，别忘了留点时间给自己放松。",
            ]
        case (.bedtime, false): [
                "已经很晚了，早点休息吧。",
                "夜深了，早点合上电脑去睡个好觉吧。",
            ]
        case (.bedtime, true): [
                "人，已经很晚了，我们早点休息吧。",
                "人，夜好深啦，快关机和我一起睡觉吧。",
            ]
        case (.tomorrow, false): [
                "今天辛苦了，余下的事留给明天吧。",
                "今天已经做够多了，剩下的明天精神好再说。",
            ]
        case (.tomorrow, true): [
                "人，今天辛苦了，明天我再陪你吧。",
                "人，今天已经超棒了，剩下的明天再陪你做。",
            ]
        case (.posture, false): [
                "换个坐姿，坐得舒服一点吧。",
                "检查一下坐姿，背微微挺直，脚放稳吧。",
                "别探头太近，把身子往后靠一靠吧。",
            ]
        case (.posture, true): [
                "人，换个舒服的坐姿吧。",
                "人，别缩成一团啦，坐端正一点更舒服。",
                "人，离屏幕远一点呀，靠在椅背上歇歇腰。",
            ]
        case (.stretch, false): [
                "放松肩颈，轻轻伸展一下吧。",
                "把紧绷的肩膀放下来，慢慢转一转脖子吧。",
                "举起双臂伸个大大的懒腰，舒展一下后背吧。",
            ]
        case (.stretch, true): [
                "人，放松肩颈，和我伸个懒腰吧。",
                "人，肩膀都耸起来啦，快松开和我伸懒腰。",
                "人，一起把胳膊举高高，伸个舒服的懒腰吧。",
            ]
        case (.breathe, false): [
                "慢慢呼吸，给自己一点空隙吧。",
                "深吸一口气，再慢慢呼出来，节奏放缓一点。",
                "不用一直紧绷着，缓缓吐口气放松下来吧。",
            ]
        case (.breathe, true): [
                "人，慢慢呼吸，我陪着你。",
                "人，和我一起深呼吸吧，吸气，再慢慢呼气。",
                "人，吐出一口长气吧，一切都可以慢慢来。",
            ]
        case (.focusCompleted, false): [
                "时间到啦，歇一会儿吧～",
                "这一段专注完成啦，放松一下吧～",
                "辛苦啦，起来活动一下再继续吧～",
            ]
        case (.focusCompleted, true): [
                "人，时间到啦，该休息了～",
                "人，专注完成啦，快过来歇一会儿～",
                "人，这一轮真稳呀，陪我休息一下吧～",
            ]
        case (.restCompleted, false): [
                "休息结束啦，按自己的节奏继续吧～",
                "充好电啦，轻轻回到手头的事吧～",
                "状态回来了，准备开始下一段吧～",
            ]
        case (.restCompleted, true): [
                "人，休息好啦，我陪你继续～",
                "人，充好电啦，我们接着慢慢推进吧～",
                "人，歇好了吗？我继续在旁边陪你～",
            ]
        case (.noteCreated, false): [
                "我记住了，记得回来看看～",
                "帮你收好这条便签啦，需要时随时翻看～",
                "记下来啦，这下不用一直挂在心上了～",
            ]
        case (.noteCreated, true): [
                "人，我记住了，记得回来看看～",
                "人，我已经记在小本本里啦，随时来看～",
                "人，放心交给我记着吧，不会弄丢的～",
            ]
        case (.noteUpdated, false): [
                "更新好了，记得回来看看～",
                "最新内容已经存好啦，随时回来看看～",
                "改动收好啦，需要时一眼就能找到～",
            ]
        case (.noteUpdated, true): [
                "人，更新好了，记得回来看看～",
                "人，已经按新的改好啦，我替你记着～",
                "人，新内容记牢啦，回头随时来翻看～",
            ]
        }
    }

    public func localizedMessage(petEnabled: Bool, language: AppLanguage) -> String {
        localizedMessage(petEnabled: petEnabled, language: language, variantIndex: 0)
    }

    public func localizedMessage(
        petEnabled: Bool, language: AppLanguage, variantIndex: Int, decorationIndex: Int = 0
    ) -> String {
        let keys = localizationKeys(petEnabled: petEnabled)
        let key = keys[keys.indices.contains(variantIndex) ? variantIndex : 0]
        let body = AppLocalization.string(key, language: language)
        let decorations = decorations(petEnabled: petEnabled)
        let decoration = decorations[decorations.indices.contains(decorationIndex) ? decorationIndex : 0]
        return "\(body) \(decoration)"
    }

    public func localizedMessages(petEnabled: Bool, language: AppLanguage) -> [String] {
        localizationKeys(petEnabled: petEnabled).indices.map {
            localizedMessage(petEnabled: petEnabled, language: language, variantIndex: $0)
        }
    }

    public func decorations(petEnabled: Bool) -> [String] {
        switch self {
        case .rest, .focusCompleted: ["🍵", "🛌", "🛏️", "😌", "😴", "(˘ω˘)", "(｡-ω-｡)"]
        case .water: ["💧", "☕️", "🍵", "🥛"]
        case .eyeDrops: ["💧", "👀", "(｡•́‿•̀｡)"]
        case .walk: ["🌿", "🍃", "🚶", "🚶🏻", "🚶🏼", "🚶🏽", "🚶🏾", "🚶🏿", "٩(ˊᗜˋ*)و"]
        case .posture: ["🌿", "🍃", "😌", "(๑•̀ㅂ•́)و✧"]
        case .breathe, .relaxFace: ["🌿", "🍃", "😌", "(˘ω˘)", "(｡-ω-｡)"]
        case .window: ["🌿", "🍃", "🪟", "(◕‿◕)"]
        case .wrists: ["👐", "🙌", "٩(ˊᗜˋ*)و"]
        case .praise: ["✨", "🌟", "💛", "(๑•̀ㅂ•́)و✧", "(｡•̀ᴗ-)✧", "٩(ˊᗜˋ*)و"]
        case .eyes, .blink: ["👀", "😌", "(◕‿◕)", "(˘ω˘)"]
        case .morning: ["🌅", "☀️", "🌤️", "(◕‿◕)"]
        case .breakfast: ["🥐", "🍞", "🥣", "(๑´ڡ`๑)"]
        case .lunch, .dinner: ["🍚", "🍲", "🥣", "(๑´ڡ`๑)"]
        case .nap: ["💤", "🛌", "🛏️", "😴", "(˘ω˘)"]
        case .afternoon: ["🍵", "☕️", "🍃", "(｡•̀ᴗ-)✧"]
        case .evening, .bedtime, .tomorrow: ["🌙", "🌃", "⭐️", "😌", "(｡-ω-｡)"]
        case .stretch, .restCompleted: [
                petEnabled ? "(๑•̀ㅂ•́)و✧" : "🌿", "🙌", "🍃", "٩(ˊᗜˋ*)و", "(｡•̀ᴗ-)✧",
            ]
        case .noteCreated: ["📝", "📒", "✍️", "(｡•̀ᴗ-)✧"]
        case .noteUpdated: ["📌", "📝", "✅", "(๑•̀ㅂ•́)و✧"]
        }
    }
}

public struct UserCareSchedule: Sendable {
    public static let reminderInterval: TimeInterval = UserCareInterval.defaultSeconds
    public static let naturalBreakInterval: TimeInterval = 5 * 60

    private var activeSince: TimeInterval?
    private var lastReminder: UserCareReminder?
    public private(set) var interval: TimeInterval

    public init(interval: TimeInterval = UserCareInterval.defaultSeconds) {
        self.interval = UserCareInterval.normalized(interval)
    }

    public var isWorking: Bool { activeSince != nil }

    public mutating func reset() {
        activeSince = nil
    }

    public mutating func setInterval(_ interval: TimeInterval) {
        let interval = UserCareInterval.normalized(interval)
        guard self.interval != interval else { return }
        self.interval = interval
        reset()
    }

    public func timeUntilReminder(at uptime: TimeInterval) -> TimeInterval {
        guard let activeSince else { return interval }
        return max(0, activeSince + interval - uptime)
    }

    public mutating func update(
        at uptime: TimeInterval,
        isActive: Bool,
        idleSeconds: TimeInterval?,
        localHour: Int,
        chooseIndex: (Range<Int>) -> Int = { Int.random(in: $0) }
    ) -> UserCareReminder? {
        guard isActive, let idleSeconds,
              idleSeconds >= 0, idleSeconds < Self.naturalBreakInterval else {
            reset()
            return nil
        }
        guard let activeSince else {
            self.activeSince = uptime
            return nil
        }
        guard uptime >= activeSince + interval else { return nil }

        // A delayed tick consumes one interval, so hidden or suspended time cannot build a backlog.
        self.activeSince = uptime
        let reminders = Self.scheduledReminders(for: localHour)
        let candidates = reminders.filter { $0 != lastReminder }
        let reminder = candidates[chooseIndex(candidates.indices)]
        lastReminder = reminder
        return reminder
    }

    public static func scheduledReminders(for localHour: Int) -> [UserCareReminder] {
        var reminders: [UserCareReminder] = [
            .rest, .water, .walk, .eyes, .posture, .stretch, .breathe, .blink, .eyeDrops,
            .wrists, .window, .relaxFace, .praise,
        ]
        switch localHour {
        case 6..<10:
            reminders += [.morning, .breakfast]
        case 10..<12:
            reminders += [.morning]
        case 12..<14:
            reminders += [.lunch, .nap]
        case 14..<18:
            reminders += [.afternoon]
        case 18..<20:
            reminders += [.dinner, .evening]
        case 20..<23:
            reminders += [.evening]
        case 23, 0..<6:
            reminders += [.bedtime, .tomorrow]
        default:
            break
        }
        return reminders
    }
}
