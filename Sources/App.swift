import SwiftUI
import Combine
import Foundation

@MainActor final class Dashboard: ObservableObject {
    @Published var data: [String:MarketSnapshot] = [:]
    @Published var errors: [String:String] = [:]
    @Published var loading = false
    @Published var now = Date()
    private var task: Task<Void,Never>?
    func start() {
        guard task == nil else {return}
        task = Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(nanoseconds:20_000_000_000)
            }
        }
    }
    func refresh() async {
        guard !loading else {return}
        loading = true
        defer { loading = false; now = Date() }
        await withTaskGroup(of:(String,Result<MarketSnapshot,Error>).self) { group in
            for coin in ["ETHUSDT","BTCUSDT"] {
                group.addTask {
                    do {return (coin,.success(try await Binance.fetch(coin)))}
                    catch {return (coin,.failure(error))}
                }
            }
            for await (coin,result) in group {
                switch result {
                case .success(let s): data[coin] = s; errors.removeValue(forKey:coin)
                case .failure(let e): errors[coin] = e.localizedDescription
                }
            }
        }
    }
    func stale(_ symbol:String) -> Bool {
        guard let snap = data[symbol] else {return true}
        return errors[symbol] != nil || now.timeIntervalSince(snap.date) > 90
    }
}

@main struct MarketPulseApp: App {
    @StateObject private var model = Dashboard()
    var body: some Scene {
        WindowGroup("Market Pulse") { ContentView(model:model).frame(minWidth:780,minHeight:560) }
        .defaultSize(width:920,height:620)
    }
}

struct ContentView: View {
    @ObservedObject var model: Dashboard
    var timer = Timer.publish(every:1,on:.main,in:.common).autoconnect()
    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {
                VStack(alignment:.leading,spacing:5) {
                    Text("Market Pulse").font(.system(size:28,weight:.bold))
                    Text("Binance USDT-M perpetual · 20 sn yenileme").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if model.loading { ProgressView().controlSize(.small) }
                Button { Task {await model.refresh()} } label: { Label("Yenile",systemImage:"arrow.clockwise") }
                    .disabled(model.loading)
            }
            HStack(alignment:.top,spacing:16) {
                CoinCard(symbol:"ETHUSDT",model:model)
                CoinCard(symbol:"BTCUSDT",model:model)
            }
            Spacer(minLength:0)
            Text("AL/SAT BASKISI = teknik sınıflandırma, emir veya kişisel işlem önerisi değil. Kapalı mumlar kullanılır; veri eskirse BEKLE GÖR. Finansal danışman değilim.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
        .padding(24)
        .background(Color(nsColor:.windowBackgroundColor))
        .onAppear {model.start()}
        .onReceive(timer) {model.now = $0}
    }
}

struct CoinCard: View {
    let symbol:String
    @ObservedObject var model:Dashboard
    private var row:MarketSnapshot? {model.data[symbol]}
    private var stale:Bool {model.stale(symbol)}
    private var bias:Bias {
        guard !stale, let s = row else {return .wait}
        if symbol == "ETHUSDT", s.analysis.bias != .wait {
            guard !model.stale("BTCUSDT"), model.data["BTCUSDT"]?.analysis.bias == s.analysis.bias else {return .wait}
        }
        return s.analysis.bias
    }
    private var tone:Color {bias == .buy ? .green : bias == .sell ? .red : .orange}
    func usd(_ n:Double?) -> String {
        guard let n else {return "—"}
        return n.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier:"tr_TR"))) + " $"
    }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Image(systemName:symbol.hasPrefix("ETH") ? "diamond.fill" : "bitcoinsign.circle.fill")
                    .font(.title2).foregroundStyle(symbol.hasPrefix("ETH") ? Color.indigo : Color.orange)
                Text(symbol.hasPrefix("ETH") ? "Ethereum" : "Bitcoin").font(.headline)
                Spacer()
                Circle().fill(stale ? Color.orange : Color.green).frame(width:8,height:8)
                Text(stale ? "TEYİTSİZ" : "GÜNCEL").font(.caption2).foregroundStyle(.secondary)
            }
            Text(usd(row?.price)).font(.system(size:32,weight:.semibold,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            HStack {
                if let s = row {
                    Text(String(format:"%+.2f%% · 24s",s.change)).foregroundStyle(s.change >= 0 ? Color.green : Color.red)
                }
                Spacer()
                Text(bias.rawValue).font(.caption.bold()).padding(.horizontal,10).padding(.vertical,6).background(tone.opacity(0.13),in:Capsule()).foregroundStyle(tone)
            }
            if let s = row {
                Sparkline(values:s.candles.suffix(48).map(\.close),color:stale ? .gray : .accentColor)
                    .frame(height:84)
                Text("Son 12 saat · 15 dk kapanış").font(.caption2).foregroundStyle(.secondary)
                Divider()
                metric("Direnç",usd(s.analysis.resistance),.red)
                metric("Destek",usd(s.analysis.support),.green)
                metric("Funding",String(format:"%+.4f%%",s.funding*100),.primary)
                metric("Açık pozisyon",String(format:"%.2f milyar $",s.interest*s.price/1e9),.primary)
                metric("Hacim / ortalama",String(format:"%.2f×",s.analysis.volumeRatio),.primary)
                metric("Taker alım",String(format:"%.1f%%",s.analysis.buyShare*100),.primary)
                Text(stale ? "Son değerler eski; yeni veri bekleniyor." : bias != s.analysis.bias ? "BTC yön teyidi eksik." : s.analysis.reason)
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Text("Veri: "+s.date.formatted(date:.omitted,time:.standard)).font(.caption2).foregroundStyle(.secondary)
            } else {
                Spacer().frame(height:110)
                Text(model.errors[symbol] ?? "Binance verisi yükleniyor…").foregroundStyle(.secondary)
            }
            if let e = model.errors[symbol] {Text(e).font(.caption).foregroundStyle(.orange)}
        }
        .padding(18)
        .frame(maxWidth:.infinity,minHeight:460,alignment:.topLeading)
        .background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:16))
        .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.secondary.opacity(0.16)))
    }
    func metric(_ name:String,_ value:String,_ color:Color) -> some View {
        HStack {Text(name).foregroundStyle(.secondary);Spacer();Text(value).foregroundStyle(color).monospacedDigit()}
            .font(.subheadline)
    }
}

struct Sparkline: View {
    let values:[Double]
    let color:Color
    var body:some View {
        GeometryReader { g in
            if values.count > 1, let mn = values.min(), let mx = values.max() {
                let range = max(mx-mn,0.01)
                let points = values.enumerated().map { i,v in CGPoint(x:g.size.width*CGFloat(i)/CGFloat(values.count-1),y:8+(g.size.height-16)*CGFloat((mx-v)/range)) }
                Path { p in
                    p.move(to:points[0])
                    for point in points.dropFirst() {p.addLine(to:point)}
                }.stroke(color,style:StrokeStyle(lineWidth:2,lineCap:.round,lineJoin:.round))
            }
        }
        .background(Color.secondary.opacity(0.05),in:RoundedRectangle(cornerRadius:8))
    }
}
