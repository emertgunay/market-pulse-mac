# Market Pulse — Mac
Binance ETH/USDT ve BTC/USDT USDT-M perpetual için Türkçe, yerel SwiftUI piyasa panosu. API anahtarı gerekmez; hesap veya emir erişimi yoktur.

## Başlat
macOS 13+ ve Xcode Command Line Tools gerekir. Apple Silicon veya Intel Mac üzerinde:
```sh
./build.sh
open "dist/Market Pulse.app"
```
Her 20 saniyede veriler yenilenir. Ağ/API hatasında son veri açıkça eski olarak işaretlenir ve sınıflandırma BEKLE GÖR olur. Binance erişimi bölgeye/ağa göre değişebilir.

## Yöntem
- Binance mark fiyatı, 24 saatlik kontrat değişimi, tahmini funding ve açık pozisyon miktarı.
- 15 dakika, 1 saat ve 4 saat tamamlanmış mumlar; açık mumlar analiz dışı.
- Destek/direnç: 1 ve 4 saatlik son 60 mumda yerel salınım dip/tepelerinin fiyata en yakın alt/üst değerleri (uç değerler dahil). Kesin seviyeler değil, teknik referanslardır.
- AL BASKISI / SAT BASKISI: üç zaman diliminde EMA20 yön uyumu, son 15dk hacminin önceki 20 mum ortalamasının en az 1,15 katı olması ve taker alım oranının %53 üstü / %47 altı olması. ETH için BTC yönü de uyumlu olmalıdır. Aksi halde BEKLE GÖR.
- Bu basit, doğrulanmış başarı oranı bulunmayan kurallar teknik sınıflandırmadır, al/sat önerisi değildir. İşlem açmaz, emir vermez.
