import Foundation
@main struct EngineTests {
    static func main() {
        let now = Date(timeIntervalSince1970: 1800000000)
        func sample(step:Double, interval:Double, share:Double) -> [Candle] {
            (0..<40).map { i in
                let end = now.addingTimeInterval(-Double(40-i)*interval+interval-3)
                let c = 1500 + Double(i)*step
                let v = i == 39 ? 200.0 : 100.0
                return Candle(openTime:end.addingTimeInterval(-interval),closeTime:end,open:c-step/2,high:c+abs(step)+1,low:c-abs(step)-1,close:c,volume:v,takerBuy:v*share)
            }
        }
        let bullish = Engine.analyze(price:1540,fast:sample(step:1,interval:900,share:0.6),hourly:sample(step:1,interval:3600,share:0.6),four:sample(step:1,interval:14400,share:0.6),now:now)
        precondition(bullish.bias == .buy)
        let bearish = Engine.analyze(price:1460,fast:sample(step:-1,interval:900,share:0.4),hourly:sample(step:-1,interval:3600,share:0.4),four:sample(step:-1,interval:14400,share:0.4),now:now)
        precondition(bearish.bias == .sell)
        let neutral = Engine.analyze(price:1540,fast:sample(step:1,interval:900,share:0.5),hourly:sample(step:1,interval:3600,share:0.5),four:sample(step:1,interval:14400,share:0.5),now:now)
        precondition(neutral.bias == .wait)
        let missing = Engine.analyze(price:1540,fast:[],hourly:[],four:[],now:now)
        precondition(missing.bias == .wait)
        let stale = Engine.analyze(price:1540,fast:sample(step:1,interval:900,share:0.6),hourly:sample(step:1,interval:3600,share:0.6),four:sample(step:1,interval:14400,share:0.6),now:now.addingTimeInterval(7200))
        precondition(stale.bias == .wait)
        precondition(bullish.support! < 1540 && bullish.resistance! > 1540)
        print("6 engine checks passed")
    }
}
