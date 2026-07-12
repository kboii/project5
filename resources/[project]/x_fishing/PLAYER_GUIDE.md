x_fishing — Oyuncu Rehberi
===========================

Genel
-----
x_fishing, QBCore tabanlı ve x_ui ile NUI entegrasyonu yapan gelişmiş balıkçılık mesleği sistemidir. Bu rehber oyunculara sistemin nasıl kullanılacağını gösterir.

Temel komutlar
--------------
- /balik tut
  - Seçili ekipman (UI'da belirttiğiniz bait ve rod) ile en yakın balık bölgesinde oltayı atar.
- /balik magaza
  - Balıkçılık mağazasını (x_ui app) açar. Buradan yem, olta vb. satın alma UI'si gelmesi planlandı.
- /balik status
  - Size balıkçılık seviyenizi, toplam XP ve yakalanan tür sayısını gösterir.
- /balik help
  - Küçük yardım menüsü gösterir.

NUI (Balıkçılık UI)
------------------
- UI, x_ui içinden açılır (uygulama adı: fishing).
- UI'de bait ve rod seçimi yapın, ardından "TUT" (Start) butonuna basın. UI seçimi otomatik olarak /balik tut veya doğrudan cast başlatmada kullanılacaktır.
- Minigame açıldığında ekranda balığı kancanın üzerinde tutmaya çalışırsınız. Mouse veya W/S ile kancayı hareket ettirin. Space kısa çekiş (reel) sağlar.

Ekipman ve dayanıklılık
-----------------------
- Olta, makara, misina ve kancaların dayanıklılığı bulunmaktadır. Her olumlu yakalama veya zorlu av, ekipmanın dayanıklılığını azaltabilir.
- Dayanıklılığı 0 olan ekipman kırılır ve envanterden silinir. Tamir kitleriyle (rod_repair_kit / rod_repair_kit_pro) tamir yapabilirsiniz (tamir UI ileride eklenecek).

Seviye ve ödüller
------------------
- Balık tutarak XP kazanırsınız. XP: balık türü, boyu, nadirlik ve görev başarımına bağlıdır.
- Seviye atladığınızda (ör. 5, 10, 15...) otomatik ödüller (para ve item) verilir.
- Rütbe isimleri (örnek): 1: Çaylak, 5: Denizci Adayı, 10: Profesyonel Balıkçı, 20: Açık Deniz Balıkçısı, 30: Küçük Tekne Sahibi, 40: Master Fisher, 70: Efsanevi Balıkçı

Yem tüketimi
------------
- Yem (bait) cast anında tüketilir. Bu sunucu kuralıdır — oltayı attığınızda seçili yem envanterden 1 adet düşer.

Blip ve bölgeler
-----------------
- Haritada balıkçılık mağazası blipi ve bölge blipleri gösterilir. Bölgeye yaklaştığınızda 3D bilgi ve bildirim görürsünüz.

Veritabanı
---------
- Olası tablolar: fishing_players, fishing_index, fishing_gear.
- Sunucu yöneticileri için x_fishing/install_tables.sql dosyasını çalıştırarak gerekli tabloları oluşturabilirsiniz.

Sınırlar ve güvenlik
--------------------
- Sunucu tarafı doğrulamaları: cast token handshake, koordinat/bölge doğrulama, minigame sonucu sanity kontrolleri (boy, ağırlık sınırları).
- Cast başına cooldown uygulanır (varsayılan 5 saniye) spam önlemek için.

Yönetim / Admin
---------------
- Adminler için ileride debug komutları (/fishingreload, /givefish, /giveboat) eklenecektir.

Sorun giderme
-------------
- Eğer minigame açılmıyorsa x_ui resource yüklü ve güncel olmalıdır.
- Eğer itemler gözükmüyor veya verilemiyorsa QBCore item tanımlarınıza fish_*, bamboo_rod, carbon_rod, worm vb. itemleri eklediğinizden emin olun. x_fishing/server/items.lua otomatik tanımlama denemesi yapar, ancak sunucu yapılandırmanıza bağlı olarak manuel ekleme gerekebilir.

Gelişmiş notlar (Sunucu yöneticileri için)
-----------------------------------------
- DB: hem oxmysql hem de MySQL.Async için wrapper mevcut. Eğer başka bir MySQL driver kullanıyorsanız adaptasyon gerekebilir.
- Item tanımları: x_fishing/server/items.lua, QBCore.Shared.Items içine otomatik kayıt denemesi yapar; başarısız olursa log verir.
- Level ödülleri ve rütbe isimleri config/levels.lua içinde özelleştirilebilir.

İletişim
-------
Herhangi bir hata veya entegrasyon isteğiyle gelin; sistem proje içindeki x_ui ve x_core ile uyumlu hale getirildi ve kullanıma hazır hale getirilmeye çalışıldı.
