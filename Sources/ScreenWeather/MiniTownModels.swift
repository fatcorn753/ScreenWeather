import AppKit
import CoreGraphics

enum RoofStyle {
    case flat
    case gabled
    case slopedLeft
    case slopedRight
}

struct TownWindow {
    let col: Int
    let row: Int
    var isLit: Bool
    var warmth: CGFloat   // 0 = warm amber, 1 = soft yellow-white
}

enum ShopKind {
    case cafe
    case bookstore
    case izakaya
    case laundromat
    case convenience
    case hotel
}

/// 歩行者のリアルな日常属性
enum PersonArchetype {
    case casual
    case salaryman       // スーツ＋革のブリーフケース
    case student         // リュックサック
    case traveler        // キャリーケースを引く
    case parentStroller  // ベビーカーを押してゆっくり歩く親子
    case elderly         // 杖をついてマイペースに歩くお年寄り
}

enum NeonSignKind {
    case verticalBar
    case heart
}

struct TownNeonSign {
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
    let hue: CGFloat
    let kind: NeonSignKind
    let flickerSeed: CGFloat
}

struct TownBuilding {
    let x: CGFloat
    let width: CGFloat
    let height: CGFloat
    let roofStyle: RoofStyle
    let roofHeight: CGFloat
    let shade: CGFloat    // 0.08 ... 0.18 darkness
    let depthLayer: Int   // 0 = background, 1 = foreground
    let cols: Int
    let rows: Int
    var windows: [TownWindow]
    var snowDepth: CGFloat = 0
    // (1) 煙突
    var hasChimney: Bool = false
    var chimneyOffset: CGFloat = 0     // 建物左端からの x
    var smokeTimer: CGFloat = 0
    var smokeFactor: CGFloat = 1
    // (2) 物干し（屋上 or ベランダ）& 干す/取り込む住人
    var hasClothesline: Bool = false
    var isBalconyLaundry: Bool = false
    var balconyY: CGFloat = 0
    var laundryAmount: CGFloat = 1     // 1 = 干してある, 0 = 取り込み済み
    var laundryPersonFade: CGFloat = 0 // 0...1 作業中の住人の表示度
    var laundryIsRetrieving: Bool = false
    var laundryHues: [CGFloat] = []
    var laundrySeed: CGFloat = 0
    // (6) 1階の小さなお店(カフェ / 本屋)
    var hasShop: Bool = false
    var shopKind: ShopKind = .cafe
    var shopAwningHue: CGFloat = 0.02
    var shopDoorOffset: CGFloat = 10
    var shopDoorOpen: CGFloat = 0
    var shopResidentGuests: Int = 1    // 店内でくつろぐ常連客 (0...2)
    var shopCafePhase: CGFloat = 0     // コーヒーを飲む・話すアニメーション位相
    var shopResidentTimer: CGFloat = 20
    var hotelSceneVariant: Int = 0     // ホテル入店時の窓ミニストーリー種別 (0...2)
    // (7) 家族の生活が4つの窓から見える2階建て住宅（いつもの街に1軒）
    var isFamilyHouse: Bool = false
    var familyPhase: CGFloat = 0
    var familyDoorOffset: CGFloat = 10
    var familyDoorOpen: CGFloat = 0
    var familyDoorCooldown: CGFloat = 12
    // (8) ひとり暮らしアパート（いつもの街・4部屋でPC作業/スマホ寝落ち/筋トレ/TV）
    var isApartmentHouse: Bool = false
    var apartmentPhase: CGFloat = 0
    // (9) ネオン街のガラス張り雑居ビル（2Fバーカウンター＋3Fカラオケ/ラウンジ）
    var isNeonLoungeBuilding: Bool = false
    var loungePhase: CGFloat = 0
    // (10) 静的キャッシュに焼く日本建築ディテール（CPU負荷ゼロ）
    var hasWaterTank: Bool = false
    var waterTankOffset: CGFloat = 0
    var hasAntenna: Bool = false
    var antennaOffset: CGFloat = 0
    var hasFireEscape: Bool = false
    var fireEscapeRight: Bool = true
    var acUnitYs: [CGFloat] = []
    var acUnitsOnRight: Bool = false

    var roofTopY: CGFloat {
        height + roofHeight
    }
}

struct StreetLamp {
    let x: CGFloat
    let height: CGFloat
}

struct TownTree {
    let x: CGFloat
    let trunkHeight: CGFloat
    let crownRadius: CGFloat
    var snowDepth: CGFloat = 0
}

struct TownPerson {
    var x: CGFloat
    var direction: CGFloat        // +1 right, -1 left
    var baseSpeed: CGFloat        // pt/s
    var walkPhase: CGFloat
    var height: CGFloat           // 14 ... 18 pt
    var umbrellaHue: CGFloat      // colorful small umbrellas
    var umbrellaOpen: CGFloat     // 0.0 (closed) ... 1.0 (open)
    var umbrellaTilt: CGFloat
    var startledTimer: CGFloat    // brief speed-up on lightning
    var pauseTimer: CGFloat       // occasional brief stop
    var shelteredAmount: CGFloat = 0  // 0...1 when sharing the mouse umbrella
    var heartPhase: CGFloat = 0
    var buildingSnowmanID: UUID? = nil
    var isShoveling: Bool = false
    var shovelPhase: CGFloat = 0
    var shovelDuration: CGFloat = 0
    var didScoopThisCycle: Bool = false

    let id = UUID()
    var standing: Bool = false        // 毎フレーム更新。立ち止まり中の描画用
    var idlePhase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
    var fade: CGFloat = 1             // 電停での乗降フェード
    // (4) 犬
    var hasDog: Bool = false
    var dogX: CGFloat = 0
    var dogPhase: CGFloat = 0
    var dogTail: CGFloat = 0
    var dogHop: CGFloat = 0
    var dogCoat: Int = 0
    // (3) 立ち話
    var chatPartnerID: UUID? = nil
    var chatTimer: CGFloat = 0
    var chatPhase: CGFloat = 0
    var chatRole: CGFloat = 0
    var chatSlotX: CGFloat = 0
    var chatOriginalDirection: CGFloat = 1
    var chatCooldown: CGFloat = 0
    // (3) 電停
    var stopIndex: Int? = nil
    var waitTimer: CGFloat = 0
    var isBoarding: Bool = false
    var boardDelay: CGFloat = 0
    var boardTargetX: CGFloat = 0
    var isRiding: Bool = false
    var isAlighting: Bool = false
    var alightDelay: CGFloat = 0      // 降車時の時間差
    var isOffDuty: Bool = false       // 時間帯(夜/深夜など)でお休み中
    // (5) 落ち葉掃き / お花見
    var isSweeping: Bool = false
    var sweepPhase: CGFloat = 0
    var sweepDuration: CGFloat = 0
    var sweepPileID: UUID? = nil
    var picnicID: UUID? = nil
    var seatX: CGFloat = 0
    var isSitting: Bool = false
    var sitBlend: CGFloat = 0
    // (6) お店への出入り & 買い物紙袋
    var shopBuildingIndex: Int? = nil
    var shopTimer: CGFloat = 0
    var isEnteringShop: Bool = false
    var isInShop: Bool = false
    var isExitingShop: Bool = false
    var bagTimer: CGFloat = 0
    var tipsyTimer: CGFloat = 0       // 居酒屋帰りのほんのり千鳥足
    var shopCooldown: CGFloat = 0
    // (7) 雨の日に相合い傘で歩く2人組
    var isCouple: Bool = false
    // (8) 歩きスマホ（画面の青い光で顔がほんのり照らされる）
    var phoneTimer: CGFloat = 0
    var phoneCooldown: CGFloat = 0
    // (9) ナンパ＆成功後の動的ペアリング（街に1人だけ canFlirt = true）
    var canFlirt: Bool = false
    var flirtTargetID: UUID? = nil
    var flirtTimer: CGFloat = 0
    var flirtCooldown: CGFloat = 0
    var isTemporaryCouple: Bool = false
    var mergedPartnerID: UUID? = nil
    var isMergedIntoCouple: Bool = false
    var coupleDestination: ShopKind? = nil
    // (10) 複数人グループ移動（1 = 単独、3〜4 = 3〜4人のグループ）
    var groupSize: Int = 1
    // (11) 雨宿り（傘を持たない人がオーニングや電停へ駆け込み、マウス傘で歩き出す）
    var hasOwnUmbrella: Bool = true
    var isShelteringRain: Bool = false
    var shelterTargetX: CGFloat? = nil
    // (12) 流れ星を見上げる
    var stargazeTimer: CGFloat = 0
    // (13) ネオン街で手を挙げてタクシーを止めて乗車
    var isHailingTaxi: Bool = false
    var hailTimer: CGFloat = 0
    var hailCooldown: CGFloat = 0
    var isBoardingTaxi: Bool = false
    // (14) 家族の家の玄関からの帰宅/出勤演出
    var familyHouseIndex: Int? = nil
    // (15) リアルな日常属性＆細かな行動
    var archetype: PersonArchetype = .casual
    var bagIsWhiteKonbini: Bool = false
    var vendingIndex: Int? = nil
    var vendingTimer: CGFloat = 0
    var vendingCooldown: CGFloat = 0
    var benchIndex: Int? = nil
    var benchTimer: CGFloat = 0
    var benchCooldown: CGFloat = 0
    var isSprintingForTram: Bool = false
    var dogSniffTimer: CGFloat = 0
    var dogSniffCooldown: CGFloat = 0
    var isWaitingAtSignal: Bool = false
    var signalStopOffset: CGFloat = CGFloat.random(in: 8...18)
    var breathCooldown: CGFloat = CGFloat.random(in: 1.2...3.4)
    // (16) 生活の因果連鎖（自販機→ベンチ一服・朝のゴミ出し・犬同士の挨拶）
    var holdingDrinkTimer: CGFloat = 0
    var targetBenchIndex: Int? = nil
    var trashDropSpotIndex: Int? = nil
    var trashDropPause: CGFloat = 0
    var dogGreetPartnerID: UUID? = nil
    var dogGreetTimer: CGFloat = 0
    var dogGreetCooldown: CGFloat = 0
}

struct TownCyclist {
    var x: CGFloat
    var direction: CGFloat        // +1 right, -1 left
    var baseSpeed: CGFloat        // 42 ... 56 pt/s
    var pedalPhase: CGFloat
    var wheelAngle: CGFloat
    var frameHue: CGFloat
    var raincoatHue: CGFloat
    var isDelivery: Bool = false       // 背中に四角いフードデリバリーバッグ
    var isPostalScooter: Bool = false  // 赤い郵便配達カブ（ポストや住宅前で一時停止）
    var stopTimer: CGFloat = 0
    var stopCooldown: CGFloat = 0
    var isWaitingAtSignal: Bool = false
    var active: Bool
    var cooldown: CGFloat
}

struct TownSnowman {
    let id: UUID = UUID()
    let x: CGFloat
    var progress: CGFloat         // 0.0 ... 1.0
    var scale: CGFloat            // 0.85 ... 1.15
    var scarfHue: CGFloat
    var isComplete: Bool = false
}

struct TownCar {
    var x: CGFloat
    var direction: CGFloat        // +1 right, -1 left
    var speed: CGFloat
    var currentSpeed: CGFloat = 0
    var length: CGFloat
    var height: CGFloat
    var colorHue: CGFloat
    var isTaxi: Bool = false
    var isPatrolCar: Bool = false
    var isGarbageTruck: Bool = false   // 朝のゴミ収集車（青い車体＋オレンジ回転灯）
    var isDeliveryVan: Bool = false    // 宅配・コンビニ納品バン（ハザード点滅で一時停車）
    var isAmbulance: Bool = false      // レア救急車（白＋赤帯・赤色灯、周囲の車が減速して道を譲る）
    var ambulanceCooldown: CGFloat = CGFloat.random(in: 35...75)
    var isBraking: Bool = false
    var hazardTimer: CGFloat = 0       // > 0 の間ハザードランプ点滅
    var deliveryCooldown: CGFloat = 0
    var collectingTrashIndex: Int? = nil
    var dwellTimer: CGFloat = 0
    var pickupPassengerID: UUID? = nil
    var isOffDuty: Bool = false
}

/// 3層目の遠景シルエット（遠くの高層ビル・鉄塔とゆっくり点滅する赤い航空障害灯）
struct DistantLandmark {
    let x: CGFloat
    let width: CGFloat
    let height: CGFloat
    let isTower: Bool
    let hasBeacon: Bool
    let blinkPhase: CGFloat
}

/// 街の小さな信号機（赤で車・タクシーが減速停車＆ブレーキランプ点灯）
enum TrafficLightPhase {
    case green
    case yellow
    case red
}

struct TownTrafficLight {
    let x: CGFloat
    var phase: TrafficLightPhase
    var timer: CGFloat
}

/// 深夜のラーメン屋台（ネオン街の夜〜深夜にふらっと現れる湯気＆のれん屋台）
struct TownRamenStall {
    let x: CGFloat
    var fade: CGFloat = 0
    var steamTimer: CGFloat = 0
    var guestCount: Int = 2
    var phase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
}

/// 街角の光る自動販売機（通りすがりの人が立ち止まって缶を買う）
struct TownVendingMachine {
    let x: CGFloat
    let accentHue: CGFloat
    var inUse: Bool = false
}

/// 街角の木製ベンチ（休憩・スマホチェック・酔っ払いの一休み）
struct TownBench {
    let x: CGFloat
}

/// 朝のゴミ出しスポット（青いカラスよけネット＋白いゴミ袋、ゴミ収集車が回収すると消える）
struct TownTrashSpot {
    let x: CGFloat
    var amount: CGFloat = 0
    var collectedToday: Bool = false
}

/// 路面電車の踏切（電車接近で赤ランプ交互点滅＆黄黒の遮断機が下りる）
struct TownRailCrossing {
    let x: CGFloat
    var isActive: Bool = false
    var gateProgress: CGFloat = 0     // 0 = 上がっている, 1 = 下りている
    var flashPhase: CGFloat = 0
}

/// 街の電柱とゆるく垂れる電線（控えめな高さ・一部に防犯灯つき）
struct TownUtilityPole {
    let x: CGFloat
    let height: CGFloat
    let hasTransformer: Bool
    let hasSecurityLamp: Bool
    let lampSide: CGFloat             // +1 right, -1 left
}

/// 街角のオレンジ枠カーブミラー（静的キャッシュ描画）
struct TownCurveMirror {
    let x: CGFloat
    let facing: CGFloat               // +1 or -1
}

/// 電線に止まって休んだり飛び立ったりするスズメ・カラス
struct TownWireBird {
    var spanIndex: Int                // pole[spanIndex] と pole[spanIndex + 1] の間
    var wireT: CGFloat                // 0.16 ... 0.84
    var isCrow: Bool                  // true = カラス(朝夕), false = スズメ(昼)
    var facing: CGFloat               // +1 or -1
    var isFlying: Bool = false
    var x: CGFloat = 0
    var y: CGFloat = 0
    var vx: CGFloat = 0
    var vy: CGFloat = 0
    var wingPhase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
    var hopPhase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
    var stateTimer: CGFloat = CGFloat.random(in: 6...20)
}

/// 街の野良猫の状態
enum CatState {
    case walking
    case napping     // ベンチ横や建物の陰で丸まって昼寝
    case perched     // 自販機やベンチの上で尻尾をゆらゆら
    case sheltering  // 雨の日に屋根の下で雨宿り
    case petted      // カーソルをそっと合わせると足を止めて尻尾を振る
}

/// 街角を気まぐれに歩く野良猫
struct TownStrayCat {
    var x: CGFloat
    var y: CGFloat = 0
    var direction: CGFloat = 1
    var walkPhase: CGFloat = 0
    var tailPhase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
    var coat: Int = 0                 // 0 = 茶トラ, 1 = ハチワレ黒白, 2 = 三毛
    var state: CatState = .walking
    var stateTimer: CGFloat = CGFloat.random(in: 8...18)
    var perchY: CGFloat = 0
}

/// 歩道で餌をついばみ、人やカーソルが近づくとパタパタ飛び立つハト
struct TownPigeon {
    var x: CGFloat
    var y: CGFloat = 0
    var vx: CGFloat = 0
    var vy: CGFloat = 0
    var direction: CGFloat = 1
    var isFlying: Bool = false
    var peckPhase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
    var wingPhase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
    var stateTimer: CGFloat = CGFloat.random(in: 3...8)
    var landingX: CGFloat = 0
}

/// 日本の赤い郵便ポスト
struct TownMailbox {
    let x: CGFloat
}

/// たまに現れる小さな道路工事（光るカラーコーン＋赤い誘導棒を振る警備員）
struct TownRoadworkEvent {
    var active: Bool = false
    var x: CGFloat = 0
    var fade: CGFloat = 0
    var duration: CGFloat = 0
    var cooldown: CGFloat = CGFloat.random(in: 35...65)
    var wavePhase: CGFloat = 0
}

/// 遠くの高空をゆっくり斜めに横切る飛行機（赤・白の点滅航空灯）
struct TownAirplane {
    var active: Bool = false
    var x: CGFloat = 0
    var y: CGFloat = 175
    var vx: CGFloat = 16
    var vy: CGFloat = 1.4
    var blinkPhase: CGFloat = 0
    var cooldown: CGFloat = CGFloat.random(in: 18...40)
}

/// ハザード停車した宅配バンから降りて玄関へ段ボールを届ける配達員
struct TownDeliveryCourier {
    var active: Bool = false
    var carIndex: Int = 0
    var buildingIndex: Int? = nil
    var x: CGFloat = 0
    var vanX: CGFloat = 0
    var doorX: CGFloat = 0
    var direction: CGFloat = 1
    var walkPhase: CGFloat = 0
    var carryingBox: Bool = true
    var returning: Bool = false
    var pauseAtDoor: CGFloat = 0
    var fade: CGFloat = 0
}

struct TownTram {
    var x: CGFloat
    var direction: CGFloat
    var speed: CGFloat
    var length: CGFloat
    var height: CGFloat
    var active: Bool
    var cooldown: CGFloat
    var currentSpeed: CGFloat = 0
    var isDwelling: Bool = false
    var dwellTimer: CGFloat = 0
    var servedStops: Set<Int> = []
}

struct TramStop {
    let x: CGFloat
}

struct SmokePuff {
    var x: CGFloat
    var y: CGFloat
    var vy: CGFloat
    var age: CGFloat
    var life: CGFloat
    var radius: CGFloat
    var peak: CGFloat
    var seed: CGFloat
}

struct LeafPile {
    let id = UUID()
    var x: CGFloat
    var amount: CGFloat
    var isBurning: Bool = false
    var burnTimer: CGFloat = 0
    var smokeTimer: CGFloat = 0
    var glowPhase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
}

struct PicnicSpot {
    let id = UUID()
    var x: CGFloat
    var amount: CGFloat = 0
    var age: CGFloat = 0
    var hue: CGFloat
}

struct TownPuddle {
    let x: CGFloat
    let width: CGFloat
    let hasWarmReflection: Bool
    var neonHue: CGFloat? = nil
}

struct PuddleRipple {
    let x: CGFloat
    let maxRadius: CGFloat
    var life: CGFloat
    var maxLife: CGFloat
}

/// 怪しい尾行者イベント（前の人が振り返ると反対を向いて知らんぷりする）
struct TownStalkerEvent {
    var active: Bool = false
    var cooldown: CGFloat = 18.0
    var targetID: UUID? = nil
    var x: CGFloat = 0
    var direction: CGFloat = 1
    var walkPhase: CGFloat = 0
    var duration: CGFloat = 0
    var lookBackCooldown: CGFloat = 4.5
    var lookBackTimer: CGFloat = 0      // > 0 の間、ターゲットが振り返って尾行者が知らんぷり
    var targetSavedDir: CGFloat = 1
    var fade: CGFloat = 0
}

/// 深夜の怪盗（白い風呂敷包み）vs おまわりさん（懐中電灯）追いかけっこ
struct TownChaseEvent {
    var active: Bool = false
    var cooldown: CGFloat = 24.0
    var direction: CGFloat = 1
    var thiefX: CGFloat = 0
    var copX: CGFloat = 0
    var speed: CGFloat = 78
    var runPhase: CGFloat = 0
}

/// ネオン街のキャッチ（呼び込み）の状態
enum ToutState {
    case idle
    case pitching
    case rejected
    case guiding
    case returning
}

/// ネオン街のキャッチ（夕方〜深夜に出没、通りすがりに並走して声かけ＆たまにスルーされる）
struct TownTout {
    let id = UUID()
    let homeX: CGFloat
    let shopBuildingIndex: Int?
    var x: CGFloat
    var direction: CGFloat = 1
    var walkPhase: CGFloat = 0
    var idlePhase: CGFloat = CGFloat.random(in: 0...(2 * .pi))
    var state: ToutState = .idle
    var targetID: UUID? = nil
    var stateTimer: CGFloat = 0
    var cooldown: CGFloat = 5.0
    var fade: CGFloat = 0
}
