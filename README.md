# Meşk

Meşk, bir beceride harcadığın emeği ve ilerlemeyi takip eden, Türkçe bir telefon uygulamasıdır. Çalıştığın her dakika o yeteneğin seviyesine dönüşür; seviyeler, unvanlar ve başarımlar ilerlediğini gözle görmeni sağlar. Her şey telefonunda kalır, internet bağlantısı ya da hesap gerekmez.

## Neler yapabilir?

- **Yetenekler ve seviyeler:** Her yetenek 1–99 arasında seviye atlar. 99. seviye 1000 saat demektir. 99'dan sonra, ancak oraya varınca ortaya çıkan gizli kademeler gelir.
- **Unvanlar ve başarımlar:** 99 seviyenin her birinin kendine ait bir unvanı vardır. Ayrıca genel başarımlar açılır.
- **Bağlı yetenekler:** İki yeteneği birbirine bağlarsan birine harcadığın süre, diğerine küçük bir bonus olarak da yazılır.
- **Yetenek ağı:** Bütün yeteneklerini ve bağlantılarını bir ağ görünümünde görürsün. Ağ artık ayrı bir sekme değil; Yetenekler ekranında "Liste / Ağ" anahtarıyla açılır.
- **Hesapla:** Üç bölümü var: "Ne zaman varırım" (şu hızla hedefe ne zaman ulaşırsın), "Ne kadar gerekir" (belli bir tarihe yetişmek için günde ne kadar çalışmalısın) ve "Yeni bir şey" (henüz başlamadığın bir şeyi denemek için hesap). İstersen sonucu hedefine ya da yeni bir yeteneğe dönüştürürsün.
- **Karakter ve statlar:** Zihin, Beden, Yaratıcılık, Karizma, Denge ve İrade statların radar grafiğinde görünür.
- **Zamanlayıcı:** Pomodoro ya da serbest kronometre; süreleri istediğin gibi ayarlayabilir, hazır setleri kullanabilir ya da kendi setini kaydedebilirsin.
- **Alışkanlıklar:** "Süreli" (zamanlayıcıya bağlı, örneğin günde 30 dakika) ya da "Tik atmalı" alışkanlıklar, seri takibi ve takvimle. Alışkanlıklar ekranı (Bugün'deki "Tümü" ile açılır) alışkanlıkları Bugün, Bu hafta, Başka günler ve Arşiv diye gruplar; program adları "Her gün", "Haftanın belirli günleri" ve "Haftada N gün"dür.
- **Hedefler:** Bir yetenek için saat hedefi koyarsın; uygulama bu hızla ne zaman varacağını gösterir.
- **"Bu hafta" kartı ve haftalık plan:** Bugün ekranındaki kart, hedefin için bu haftanın payını, günlere dağılımını ve bugün ne kadarının yeteceğini gösterir. Çalışma günlerini istersen seçersin; seçmezsen plan her güne yayılır. Kart kıyaslarken suçlamaz: biraz geride kalırsan "toparlamak kolay" der; son tarihe yetişmek gerçekçi değilse bunu sakin bir dille söyler ve tarihi uzatmayı önerir.
- **Hedef planı:** Bugün'deki "Bu hafta" kartına ya da yetenek sayfasındaki "Haftalık plan" düğmesine dokununca açılan ekranda haftalık ilerlemeni, geçen haftaları, gelecek haftaları ve üst üste kaç hafta hedefi tamamladığını görürsün.
- **16 haftalık ısı haritası:** Her yeteneğin sayfasında son 16 haftanın hangi günlerinde çalıştığını gösteren bir ısı haritası ve bu haftanın haftalık ortalamayla karşılaştırması bulunur.
- **Çini mozaiği:** Her 25 dakikalık çalışman panoya bir çini karosu ekler; karo, yeteneğinin statına göre renklenir. 120 karo bir pano eder. Pano dolunca bir kutlama görürsün; tamamlanan panolar Mozaik ekranında saklanır.
- **Pas göstergesi:** Uzun süredir dokunmadığın yeteneklerin yanında listede bir pas halkası belirir; Bugün ekranı da "dinleniyor" diyerek nazikçe hatırlatır. Biraz çalışınca işaret kaybolur; hiçbir şey kaybetmezsin.
- **Belgeler:** Belli seviyelere varınca belge kazanırsın: Çıraklık Belgesi (Sv. 25), Kalfalık Belgesi (Sv. 50) ve İcazetname (Sv. 99). Belgeyi ekranda görür, istersen paylaşabilirsin.
- **Bildirimler:** Ayarlar → Bildirimler'de izin durumunu görür, bir deneme bildirimi gönderebilirsin. Android'de zamanlayıcı bildirimleri alarm saati gibi kurulur (zamanlayıcı çalışırken durum çubuğunda alarm simgesi görünür); Samsung telefonlarda zamanında gelmesi için pil ayarlarıyla ilgili ipucu da burada.
- **Yedekleme:** Verini tek bir dosyaya yedekler, istediğinde geri yüklersin. Geri yüklemeyi bir kez geri alabilirsin.

## Android'e kurulum

1. GitHub'da bu projenin **Actions** sekmesinden son başarılı **Android** çalışmasını aç ve en alttaki **mesk-apk** dosyasını indir (ya da sana sohbette gönderilen APK'yı kullan).
2. İndirdiğin zip'ten APK dosyasını çıkar.
3. Telefonda dosyaya dokun. İstenirse "bilinmeyen kaynaklardan yüklemeye izin ver" ayarını aç.
4. Kur ve uygulamayı aç.

Yeni sürümü (0.3.0) mevcut uygulamanın üzerine kurarsan **verilerin korunur**; uygulamayı silmene gerek yok. Güncelleme yaparken verilerin ancak yeni APK eskisiyle **aynı anahtarla imzalanmışsa** korunur. Anahtarın nasıl hazırlanacağı için: [docs/kurulum/android-imza.md](docs/kurulum/android-imza.md).

## iPhone'a kurulum (TestFlight)

iPhone'a kurulum TestFlight üzerinden yapılır. Adım adım anlatım: [docs/kurulum/ios-testflight.md](docs/kurulum/ios-testflight.md).

TestFlight sürümleri **90 gün** sonra sona erer. Bunu unutmaman için uygulama, süre dolmadan önce Bugün ve Ayarlar ekranlarında sana hatırlatma gösterir; bu durumda yeni bir sürüm yüklemen yeterli.

## Verilerin

- Her şey telefonunda durur. Uygulama internete bağlanmaz, analiz ya da reklam göndermez.
- Telefonunun kendi iCloud ya da Google yedeği açıksa Meşk'in verisi o yedeğe dahil olabilir.
- Yine de **Ayarlar → Yedek al** ile düzenli olarak yedek almanı öneririz. Yedek dosyasını Dosyalar, iCloud Drive ya da Google Drive'a kaydedebilirsin. 14 günden uzun süre yedek almazsan Bugün ekranında bir hatırlatma çıkar.
- Geri yüklerken yedeğin tarihi ve içindeki yetenek, kayıt ve alışkanlık sayısı gösterilir; onay vermeden hiçbir şey değişmez. Yanlış dosyayı yüklersen Ayarlar'daki "Geri yüklemeden önceki veriye dön" ile bir kez geri dönebilirsin.

## Geliştirici notları

- Flutter 3.50.1. Testler: `flutter test`; kod denetimi: `flutter analyze`.
- Görsel (golden) testler yalnızca Linux'ta güvenilir çalışır: `flutter test --tags golden`. Görselleri yenilemek için `flutter test --update-goldens --tags golden <dosya>`.
- GitHub iş akışları: `.github/workflows/ci.yml` (analiz ve testler), `android.yml` (imzalı APK), `ios.yml` (TestFlight yüklemesi).
- Tasarım belgesi: [docs/superpowers/specs/2026-11-21-mesk-design.md](docs/superpowers/specs/2026-11-21-mesk-design.md)
- Uygulama planı: [docs/superpowers/plans/2026-11-23-mesk-v1.md](docs/superpowers/plans/2026-11-23-mesk-v1.md)
