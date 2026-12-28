import Foundation

struct Candle: Sendable {
    let openTime: Date
    let closeTime: Date
    let open: Double
    let high: Double
    let low: Double
    let close: Double
    let volume: Double
    let takerBuy: Double

    static func parse(_ row: [Any]) -> Candle? {
        guard row.count >= 10,
              let start = row[0] as? NSNumber,
              let end = row[6] as? NSNumber else { return nil }
        func number(_ i: Int) -> Double? {
            if let s = row[i] as? String { return Double(s) }
            return (row[i] as? NSNumber)?.doubleValue
        }
        guard let o = number(1), let h = number(2), let l = number(3),
              let c = number(4), let v = number(5), let b = number(9),
              [o,h,l,c,v,b].allSatisfy({ $0.isFinite }),
              l > 0, h >= max(o,c), l <= min(o,c), v >= 0, b >= 0, b <= v else { return nil }
        return Candle(openTime: Date(timeIntervalSince1970: start.doubleValue/1000),
                      closeTime: Date(timeIntervalSince1970: end.doubleValue/1000),
                      open: o, high: h, low: l, close: c, volume: v, takerBuy: b)
    }
}

enum Bias: String, Sendable {
    case buy = "AL BASKISI", sell = "SAT BASKISI", wait = "BEKLE GÖR"
}

struct Analysis: Sendable {
    let bias: Bias
    let support: Double?
    let resistance: Double?
    let volumeRatio: Double
    let buyShare: Double
    let reason: String
}

enum Engine {
    static func ema(_ values: [Double], period: Int) -> Double {
        guard let first = values.first else { return 0 }
        let k = 2.0 / Double(period + 1)
        return values.dropFirst().reduce(first) { $0 + ($1 - $0) * k }
    }

    static func levels(_ candles: [Candle], price: Double) -> (Double?,Double?) {
        let s = Array(candles.suffix(60))
        var highs: [Double] = [], lows: [Double] = []
        if s.count >= 5 {
            for i in 2..<(s.count-2) {
                let neighbors = [s[i-2],s[i-1],s[i+1],s[i+2]]
                if neighbors.allSatisfy({ s[i].high >= $0.high }) { highs.append(s[i].high) }
                if neighbors.allSatisfy({ s[i].low <= $0.low }) { lows.append(s[i].low) }
            }
        }
        if let h = s.map(\.high).max() { highs.append(h) }
        if let l = s.map(\.low).min() { lows.append(l) }
        return (lows.filter{$0 < price}.max(), highs.filter{$0 > price}.min())
    }

    static func analyze(price: Double, fast: [Candle], hourly: [Candle], four: [Candle], now: Date) -> Analysis {
        let a = fast.filter{$0.closeTime < now}, h = hourly.filter{$0.closeTime < now}, f = four.filter{$0.closeTime < now}
        let (support,resistance) = levels(h, price: price)
        let (s4,r4) = levels(f, price: price)
        let s = [support,s4].compactMap{$0}.max()
        let r = [resistance,r4].compactMap{$0}.min()
        guard a.count >= 22, h.count >= 22, f.count >= 22,
              let last = a.last, let hl = h.last, let fl = f.last,
              now.timeIntervalSince(last.closeTime) < 1800,
              now.timeIntervalSince(hl.closeTime) < 7200,
              now.timeIntervalSince(fl.closeTime) < 28800 else {
            return Analysis(bias: .wait, support:s, resistance:r, volumeRatio:0, buyShare:0.5, reason:"Mum verisi eksik veya eski.")
        }
        let base = a.dropLast().suffix(20).map(\.volume).reduce(0,+)/20
        let vr = base > 0 ? last.volume/base : 0
        let bs = last.volume > 0 ? last.takerBuy/last.volume : 0.5
        let eH = ema(h.map(\.close),period:20), eF = ema(f.map(\.close),period:20)
        let eA = ema(a.map(\.close),period:20)
        let up = hl.close > eH && fl.close > eF && last.close > eA && bs > 0.53 && vr >= 1.15
        let down = hl.close < eH && fl.close < eF && last.close < eA && bs < 0.47 && vr >= 1.15
        let bias: Bias = up ? .buy : down ? .sell : .wait
        let reason = up ? "15dk, 1sa ve 4sa EMA20 üstünde; hacim ve taker alımları uyumlu." :
                     down ? "15dk, 1sa ve 4sa EMA20 altında; hacim ve taker satışları uyumlu." :
                     "Zaman dilimleri veya hacim aynı yönde teyit vermiyor."
        return Analysis(bias:bias,support:s,resistance:r,volumeRatio:vr,buyShare:bs,reason:reason)
    }
}

struct MarketSnapshot: Sendable {
    let symbol: String
    let price: Double
    let change: Double
    let funding: Double
    let interest: Double
    let date: Date
    let candles: [Candle]
    let analysis: Analysis
}

enum MarketError: LocalizedError {
    case invalid, http(Int)
    var errorDescription: String? {
        switch self { case .invalid: return "Binance verisi doğrulanamadı."; case .http(let n): return "Binance HTTP \(n)." }
    }
}

enum Binance {
    static let base = "https://fapi.binance.com"
    static func get(_ path: String, _ query: [String:String]) async throws -> Data {
        var url = URLComponents(string:base+path)!
        url.queryItems = query.map { URLQueryItem(name:$0.key,value:$0.value) }
        var request = URLRequest(url:url.url!)
        request.timeoutInterval = 12
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data,response) = try await URLSession.shared.data(for:request)
        guard let response = response as? HTTPURLResponse else { throw MarketError.invalid }
        guard response.statusCode == 200 else { throw MarketError.http(response.statusCode) }
        return data
    }
    static func dict(_ path:String,_ symbol:String) async throws -> [String:Any] {
        guard let value = try JSONSerialization.jsonObject(with: await get(path,["symbol":symbol])) as? [String:Any] else {throw MarketError.invalid}
        return value
    }
    static func candles(_ symbol:String,_ interval:String) async throws -> [Candle] {
        let data = try await get("/fapi/v1/klines",["symbol":symbol,"interval":interval,"limit":"80"])
        guard let rows = try JSONSerialization.jsonObject(with:data) as? [[Any]] else { throw MarketError.invalid }
        let values = rows.compactMap(Candle.parse)
        guard values.count == rows.count, values.count >= 25 else {throw MarketError.invalid}
        return values.sorted{$0.openTime < $1.openTime}
    }
    static func fetch(_ symbol:String) async throws -> MarketSnapshot {
        async let p = get("/fapi/v1/premiumIndex",["symbol":symbol])
        async let t = get("/fapi/v1/ticker/24hr",["symbol":symbol])
        async let o = get("/fapi/v1/openInterest",["symbol":symbol])
        async let a = candles(symbol,"15m")
        async let h = candles(symbol,"1h")
        async let f = candles(symbol,"4h")
        let (pd,td,od,ac,hc,fc) = try await (p,t,o,a,h,f)
        guard let pm = try JSONSerialization.jsonObject(with:pd) as? [String:Any],
              let tick = try JSONSerialization.jsonObject(with:td) as? [String:Any],
              let oi = try JSONSerialization.jsonObject(with:od) as? [String:Any],
              let px = (pm["markPrice"] as? String).flatMap(Double.init), px.isFinite, px > 0,
              let rate = (pm["lastFundingRate"] as? String).flatMap(Double.init), rate.isFinite,
              let change = (tick["priceChangePercent"] as? String).flatMap(Double.init), change.isFinite,
              let interest = (oi["openInterest"] as? String).flatMap(Double.init), interest.isFinite, interest >= 0,
              let ms = pm["time"] as? NSNumber else { throw MarketError.invalid }
        let date = Date(timeIntervalSince1970:ms.doubleValue/1000)
        let now = Date()
        guard abs(now.timeIntervalSince(date)) < 180 else {throw MarketError.invalid}
        return MarketSnapshot(symbol:symbol,price:px,change:change,funding:rate,interest:interest,date:date,
                              candles:ac.filter{$0.closeTime < now},analysis:Engine.analyze(price:px,fast:ac,hourly:hc,four:fc,now:now))
    }
}
