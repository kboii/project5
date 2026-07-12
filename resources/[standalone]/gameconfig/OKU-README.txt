CHandlingObject / Pool Full crash fix
=====================================

Bu klasör pool limitlerini yükselten gameconfig.xml'i barındırır.
ŞU AN gameconfig.xml EKSİK — onu eklemeden bu resource HATA verir.

YAPILACAK:
1. Güncel bir "gameconfig.xml" indir (FiveM build'inle UYUMLU olanı):
   - GTA5-Mods veya FiveM forum: "gameconfig" / "Enhanced gameconfig" ara.
   - ÖNEMLİ: Sunucunun GTA/FiveM sürümüne (b3095 vb.) uygun, "FiveM" için
     işaretlenmiş bir sürüm seç. Yanlış sürüm DAHA çok crash yapar.
2. İndirdiğin gameconfig.xml dosyasını BU klasöre koy:
   resources/[standalone]/gameconfig/gameconfig.xml
3. server.cfg zaten "ensure [standalone]" içerdiği için otomatik yüklenir.
   (Emin olmak için en üstlerde, qb-core'dan ÖNCE yüklenmesi idealdir.)
4. Sunucuyu TAM restart et.

Doğrulama: server konsolunda "gameconfig" resource'u hatasız "started" olmalı.
Crash tekrar ederse, FiveM crash penceresinde "Ayrıntıları göster" çıktısını
ya da CitizenFX.log son satırlarını paylaş.
