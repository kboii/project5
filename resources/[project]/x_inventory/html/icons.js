// ════════════════════════════════════════════════════════════════════════
// x_inventory — detaylı, gradientli, gölgeli SVG iconlar
// viewBox oranı = item grid boyutuyla eşleşir (çarpışmayan ID prefixleri)
// ════════════════════════════════════════════════════════════════════════
const ICONS = {

// ── Silahlar ─────────────────────────────────────────────────────────────

weapon_pistol: `<svg viewBox="0 0 150 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="wpi_s" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#72808f"/><stop offset="100%" stop-color="#36404c"/></linearGradient>
  <linearGradient id="wpi_f" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#464e5c"/><stop offset="100%" stop-color="#2b3038"/></linearGradient>
  <linearGradient id="wpi_g" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#3c4350"/><stop offset="100%" stop-color="#20242c"/></linearGradient>
</defs>
<ellipse cx="88" cy="91" rx="54" ry="5" fill="rgba(0,0,0,0.38)"/>
<path d="M44 54 L44 84 Q44 89 50 89 L70 89 Q74 89 74 84 L74 64 L48 64 Z" fill="url(#wpi_g)"/>
<path d="M47 65 L72 65 M47 69 L72 69 M47 73 L72 73 M47 77 L72 77 M47 81 L70 81" stroke="rgba(0,0,0,0.28)" stroke-width="1.3" fill="none"/>
<path d="M51 65 L51 85 M55 65 L55 85 M59 65 L59 85 M63 65 L63 85 M67 65 L67 85" stroke="rgba(0,0,0,0.14)" stroke-width="0.8" fill="none"/>
<rect x="44" y="84" width="27" height="6" rx="2" fill="#181c22"/><rect x="46" y="85" width="23" height="2.5" rx="1" fill="#252b34"/>
<rect x="44" y="53" width="90" height="14" fill="url(#wpi_f)"/>
<path d="M74 65 Q78 65 82 72 Q86 78 93 78 L93 67 L74 67 Z" fill="#272d36" stroke="#1e2329" stroke-width="0.5"/>
<rect x="80" y="65" width="3" height="13" rx="1.5" fill="#505a68"/>
<rect x="47" y="30" width="82" height="24" rx="3" fill="url(#wpi_s)"/>
<rect x="49" y="31" width="78" height="4.5" rx="2" fill="rgba(255,255,255,0.15)"/>
<path d="M113 32 L113 53 M117 32 L117 53 M121 32 L121 53 M125 32 L125 53" stroke="rgba(0,0,0,0.32)" stroke-width="2" fill="none"/>
<rect x="91" y="33" width="21" height="12" rx="2" fill="#191d23"/>
<rect x="92" y="34" width="19" height="9" rx="1" fill="#0f1216"/>
<rect x="127" y="35" width="17" height="12" rx="2" fill="#1c2028"/>
<rect x="128" y="36" width="15" height="3.5" fill="rgba(255,255,255,0.06)"/>
<circle cx="143" cy="41" r="4.5" fill="#10131a"/><circle cx="143" cy="41" r="2.5" fill="#060709"/>
<rect x="49" y="28" width="8" height="3.5" rx="1" fill="#5a6676"/><rect x="51" y="28" width="2.5" height="2" rx="0.5" fill="#90a0b4"/><rect x="54.5" y="28" width="2.5" height="2" rx="0.5" fill="#90a0b4"/>
<rect x="128" y="28" width="4.5" height="3.5" rx="1" fill="#5a6676"/><rect x="129" y="28" width="2.5" height="2" rx="0.5" fill="#90a0b4"/>
</svg>`,

weapon_rifle: `<svg viewBox="0 0 250 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="wri_w" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#806040"/><stop offset="100%" stop-color="#4a3820"/></linearGradient>
  <linearGradient id="wri_b" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#525e6c"/><stop offset="100%" stop-color="#333d48"/></linearGradient>
  <linearGradient id="wri_h" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#2e3540"/><stop offset="100%" stop-color="#1e2530"/></linearGradient>
</defs>
<ellipse cx="125" cy="89" rx="106" ry="5.5" fill="rgba(0,0,0,0.35)"/>
<path d="M10 42 Q10 34 22 34 L52 34 L56 45 L52 64 Q44 70 26 70 Q12 70 10 60 Z" fill="url(#wri_w)"/>
<path d="M15 37 Q15 34 24 34 L48 34" stroke="rgba(255,255,255,0.14)" stroke-width="1.5" fill="none"/>
<rect x="10" y="40" width="3" height="20" rx="1" fill="#363028"/>
<path d="M90 56 L90 82 Q90 86 86 86 L78 86 Q74 86 74 82 L74 62 Z" fill="url(#wri_b)"/>
<path d="M76 64 L88 64 M76 68 L88 68 M76 72 L88 72 M76 76 L88 76" stroke="rgba(0,0,0,0.3)" stroke-width="1.2" fill="none"/>
<rect x="50" y="34" width="80" height="22" rx="2" fill="url(#wri_b)"/>
<rect x="52" y="35" width="76" height="4" rx="1.5" fill="rgba(255,255,255,0.1)"/>
<rect x="52" y="32" width="78" height="3.5" rx="1" fill="#3e4858"/>
<rect x="52" y="26" width="12" height="7" rx="1.5" fill="#48546a"/><rect x="56" y="26" width="4" height="4" rx="1" fill="#6a7a90"/>
<rect x="128" y="30" width="5" height="9" rx="1.5" fill="#445060"/>
<path d="M128 33 L184 33 L186 42 L186 56 L184 65 L128 65 Z" fill="url(#wri_h)"/>
<path d="M138 34 L138 64 M150 34 L150 64 M162 34 L162 64 M174 34 L174 64" stroke="rgba(255,255,255,0.05)" stroke-width="1.2" fill="none"/>
<rect x="126" y="36" width="10" height="14" fill="#252c36"/>
<rect x="180" y="26" width="5" height="9" rx="1" fill="#48546a"/><rect x="181.5" y="27" width="2" height="3" rx="0.5" fill="#8090a8"/>
<rect x="184" y="41" width="60" height="8" rx="2" fill="#202830"/>
<rect x="185" y="41" width="58" height="2.5" rx="1" fill="rgba(255,255,255,0.06)"/>
<rect x="238" y="39" width="8" height="12" rx="1.5" fill="#181e24"/>
<path d="M86 56 L100 56 L105 80 Q105 86 100 86 L87 86 Q82 86 82 80 Z" fill="#24292e"/>
<rect x="84" y="57" width="18" height="3" rx="1" fill="#2e3540"/>
</svg>`,

weapon_knife: `<svg viewBox="0 0 33 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="wkn_b" x1="0" y1="0" x2="1" y2="0"><stop offset="0%" stop-color="#b8bec8"/><stop offset="40%" stop-color="#e4e8ee"/><stop offset="100%" stop-color="#9098a8"/></linearGradient>
  <linearGradient id="wkn_h" x1="0" y1="0" x2="1" y2="0"><stop offset="0%" stop-color="#483020"/><stop offset="100%" stop-color="#281808"/></linearGradient>
</defs>
<ellipse cx="16" cy="95" rx="10" ry="3.5" fill="rgba(0,0,0,0.4)"/>
<path d="M16 4 Q22 10 21 46 L13 46 Q11 14 16 4 Z" fill="url(#wkn_b)"/>
<path d="M16 8 L16.5 44" stroke="rgba(100,110,130,0.4)" stroke-width="1.8" fill="none"/>
<path d="M21 9 Q22.5 18 21 46" stroke="rgba(255,255,255,0.55)" stroke-width="0.9" fill="none"/>
<path d="M13 12 Q11.5 24 13 42" stroke="rgba(0,0,0,0.2)" stroke-width="1" fill="none"/>
<path d="M16 4 Q18 7 21 12 Q18 9 16 4 Z" fill="rgba(255,255,255,0.3)"/>
<rect x="8" y="45" width="17" height="5" rx="1.5" fill="#808898"/>
<rect x="9" y="45" width="15" height="2.5" rx="1" fill="rgba(255,255,255,0.18)"/>
<rect x="11" y="50" width="11" height="41" rx="3.5" fill="url(#wkn_h)"/>
<path d="M11 55 L22 55 M11 61 L22 61 M11 67 L22 67 M11 73 L22 73 M11 79 L22 79 M11 85 L22 85" stroke="rgba(0,0,0,0.4)" stroke-width="1.8" fill="none"/>
<line x1="12" y1="51" x2="12" y2="89" stroke="rgba(255,255,255,0.07)" stroke-width="1.5"/>
<ellipse cx="16" cy="91" rx="6" ry="2.5" fill="#201408"/>
</svg>`,

// ── Elektronik ────────────────────────────────────────────────────────────

phone: `<svg viewBox="0 0 50 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="pho_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#28303c"/><stop offset="100%" stop-color="#161a20"/></linearGradient>
  <linearGradient id="pho_s" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#1c6ec4"/><stop offset="100%" stop-color="#0a3468"/></linearGradient>
</defs>
<ellipse cx="25" cy="95" rx="15" ry="3.5" fill="rgba(0,0,0,0.4)"/>
<rect x="7" y="5" width="36" height="88" rx="6" fill="url(#pho_b)"/>
<rect x="7" y="6" width="2.5" height="86" rx="1.5" fill="rgba(255,255,255,0.07)"/>
<rect x="8" y="5" width="34" height="3" rx="2" fill="rgba(255,255,255,0.1)"/>
<rect x="10" y="14" width="30" height="62" rx="3" fill="url(#pho_s)"/>
<path d="M11 16 L26 16 L14 30 L11 30 Z" fill="rgba(255,255,255,0.1)"/>
<rect x="13" y="30" width="24" height="2" rx="1" fill="rgba(255,255,255,0.28)"/>
<rect x="13" y="35" width="18" height="1.5" rx="1" fill="rgba(255,255,255,0.15)"/>
<rect x="13" y="39" width="22" height="1.5" rx="1" fill="rgba(255,255,255,0.15)"/>
<rect x="13" y="43" width="16" height="1.5" rx="1" fill="rgba(255,255,255,0.12)"/>
<rect x="13" y="52" width="6" height="6" rx="1.5" fill="rgba(255,255,255,0.12)"/>
<rect x="22" y="52" width="6" height="6" rx="1.5" fill="rgba(255,255,255,0.12)"/>
<rect x="31" y="52" width="6" height="6" rx="1.5" fill="rgba(255,255,255,0.12)"/>
<rect x="18" y="80" width="14" height="2" rx="1" fill="rgba(255,255,255,0.32)"/>
<circle cx="25" cy="9" r="1.8" fill="#0a0c10"/>
<rect x="18" y="7" width="14" height="1.8" rx="0.9" fill="rgba(0,0,0,0.55)"/>
</svg>`,

radio: `<svg viewBox="0 0 50 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="rad_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#3a4250"/><stop offset="100%" stop-color="#1e2430"/></linearGradient>
</defs>
<ellipse cx="25" cy="95" rx="14" ry="3.5" fill="rgba(0,0,0,0.4)"/>
<rect x="22" y="2" width="4" height="16" rx="2" fill="#505a6a"/>
<rect x="23" y="1" width="2" height="4" rx="1" fill="#7a8898"/>
<rect x="9" y="16" width="32" height="76" rx="4" fill="url(#rad_b)"/>
<rect x="9" y="17" width="3" height="74" rx="2" fill="rgba(255,255,255,0.06)"/>
<rect x="10" y="17" width="30" height="3.5" rx="2" fill="rgba(255,255,255,0.09)"/>
<rect x="14" y="24" width="22" height="18" rx="3" fill="#161c24"/>
<path d="M16 27 L34 27 M16 30 L34 30 M16 33 L34 33 M16 36 L34 36 M16 39 L34 39" stroke="rgba(255,255,255,0.1)" stroke-width="1.2" fill="none"/>
<rect x="13" y="46" width="24" height="12" rx="2" fill="#0a2010"/>
<rect x="14" y="47" width="22" height="10" rx="1.5" fill="#0f3018"/>
<rect x="16" y="49" width="12" height="2" rx="1" fill="#3ada6a" opacity="0.85"/>
<rect x="16" y="53" width="6" height="1.5" rx="0.5" fill="#3ada6a" opacity="0.5"/>
<rect x="14" y="62" width="9" height="7" rx="1.5" fill="#2a3240"/>
<rect x="27" y="62" width="9" height="7" rx="1.5" fill="#2a3240"/>
<rect x="14" y="73" width="9" height="7" rx="1.5" fill="#c03030"/>
<rect x="27" y="73" width="9" height="7" rx="1.5" fill="#2a6030"/>
<rect x="38" y="26" width="4" height="30" rx="2" fill="#262e3a"/>
</svg>`,

// ── Yiyecek / tüketilabilir ───────────────────────────────────────────────

water: `<svg viewBox="0 0 50 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="wat_b" x1="0" y1="0" x2="1" y2="0"><stop offset="0%" stop-color="#3898e8"/><stop offset="50%" stop-color="#5ab0ff"/><stop offset="100%" stop-color="#2878c0"/></linearGradient>
  <linearGradient id="wat_l" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="rgba(255,255,255,0.35)"/><stop offset="100%" stop-color="rgba(255,255,255,0)"/></linearGradient>
</defs>
<ellipse cx="25" cy="94" rx="13" ry="4" fill="rgba(0,0,0,0.38)"/>
<rect x="18" y="5" width="14" height="10" rx="3" fill="#2060a0"/>
<rect x="19" y="5" width="12" height="4" rx="2" fill="#3080c8"/>
<rect x="19" y="14" width="12" height="6" rx="1" fill="#3070b0"/>
<rect x="18" y="19" width="14" height="2" fill="#2060a0"/>
<path d="M14 21 Q14 18 25 18 Q36 18 36 21 L36 82 Q36 88 25 88 Q14 88 14 82 Z" fill="url(#wat_b)"/>
<rect x="15" y="38" width="20" height="28" rx="2" fill="rgba(255,255,255,0.88)"/>
<rect x="16" y="40" width="18" height="3" rx="1" fill="#1858a0"/>
<rect x="17" y="46" width="16" height="1.5" rx="0.5" fill="#aac0d8"/>
<rect x="17" y="49" width="12" height="1.5" rx="0.5" fill="#aac0d8"/>
<rect x="17" y="52" width="14" height="1.5" rx="0.5" fill="#aac0d8"/>
<rect x="17" y="58" width="16" height="4" rx="1" fill="#1858a0"/>
<path d="M16 22 Q16 20 22 20 L22 84 Q15 82 14 76 L14 24 Q14 21 16 21 Z" fill="url(#wat_l)"/>
<path d="M14 30 Q14 28 36 28 M14 68 Q14 66 36 66 M14 74 Q14 72 36 72" stroke="rgba(0,0,0,0.12)" stroke-width="1.5" fill="none"/>
</svg>`,

sandwich: `<svg viewBox="0 0 50 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="san_b" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#e8c870"/><stop offset="100%" stop-color="#c8a040"/></linearGradient>
</defs>
<ellipse cx="25" cy="94" rx="18" ry="4" fill="rgba(0,0,0,0.35)"/>
<path d="M10 82 L40 82 Q42 88 25 90 Q8 88 10 82 Z" fill="url(#san_b)"/>
<path d="M10 82 Q10 80 25 79 Q40 80 40 82" fill="#c89830"/>
<path d="M9 74 Q15 70 25 72 Q35 70 41 74 L40 78 Q25 76 10 78 Z" fill="#68a840"/>
<path d="M9 74 Q12 72 17 74 M25 72 Q28 70 33 72 M41 74 Q38 72 35 74" stroke="#4a8028" stroke-width="1" fill="none"/>
<path d="M11 70 Q25 67 39 70 L40 74 Q25 72 10 74 Z" fill="#d04030"/>
<path d="M10 67 Q25 64 40 67 L41 70 Q25 68 9 70 Z" fill="#e8b020"/>
<path d="M11 62 Q25 58 39 62 L40 67 Q25 65 10 67 Z" fill="#c06040"/>
<path d="M8 52 Q8 44 25 42 Q42 44 42 52 L40 62 Q25 60 10 62 Z" fill="url(#san_b)"/>
<ellipse cx="20" cy="47" rx="1.5" ry="0.8" fill="rgba(255,255,255,0.5)" transform="rotate(-20 20 47)"/>
<ellipse cx="28" cy="45" rx="1.5" ry="0.8" fill="rgba(255,255,255,0.5)" transform="rotate(15 28 45)"/>
<ellipse cx="33" cy="49" rx="1.5" ry="0.8" fill="rgba(255,255,255,0.5)" transform="rotate(-10 33 49)"/>
</svg>`,

cigarette: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="cig_p" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#d83838"/><stop offset="100%" stop-color="#a02020"/></linearGradient>
</defs>
<ellipse cx="50" cy="94" rx="36" ry="4" fill="rgba(0,0,0,0.35)"/>
<rect x="18" y="12" width="64" height="80" rx="5" fill="url(#cig_p)"/>
<rect x="19" y="13" width="20" height="78" rx="3" fill="rgba(255,255,255,0.07)"/>
<rect x="19" y="13" width="62" height="5" rx="3" fill="rgba(255,255,255,0.15)"/>
<rect x="18" y="24" width="64" height="7" fill="#c8a020"/>
<rect x="18" y="24" width="64" height="3" fill="#e8c040"/>
<rect x="22" y="34" width="56" height="52" rx="3" fill="rgba(255,255,255,0.92)"/>
<rect x="28" y="40" width="44" height="5" rx="2" fill="#c83030"/>
<rect x="32" y="40" width="36" height="5" rx="2" fill="#e04040"/>
<rect x="28" y="49" width="44" height="2.5" rx="1" fill="#c0c8d0"/>
<rect x="28" y="54" width="36" height="2" rx="1" fill="#c0c8d0"/>
<rect x="24" y="14" width="5" height="12" rx="1" fill="#f0ece0"/><rect x="24" y="14" width="5" height="3" rx="1" fill="#d8a060"/>
<rect x="31" y="14" width="5" height="12" rx="1" fill="#f0ece0"/><rect x="31" y="14" width="5" height="3" rx="1" fill="#d8a060"/>
<rect x="38" y="14" width="5" height="12" rx="1" fill="#f0ece0"/><rect x="38" y="14" width="5" height="3" rx="1" fill="#d8a060"/>
<rect x="45" y="14" width="5" height="12" rx="1" fill="#f0ece0"/><rect x="45" y="14" width="5" height="3" rx="1" fill="#d8a060"/>
<rect x="52" y="14" width="5" height="12" rx="1" fill="#f0ece0"/><rect x="52" y="14" width="5" height="3" rx="1" fill="#d8a060"/>
<rect x="59" y="14" width="5" height="12" rx="1" fill="#f0ece0"/><rect x="59" y="14" width="5" height="3" rx="1" fill="#d8a060"/>
</svg>`,

lighter: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="ltr_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#d84820"/><stop offset="100%" stop-color="#902010"/></linearGradient>
  <linearGradient id="ltr_f" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#ffdd40"/><stop offset="60%" stop-color="#ff8800"/><stop offset="100%" stop-color="#ff4400"/></linearGradient>
  <radialGradient id="ltr_g" cx="40%" cy="30%"><stop offset="0%" stop-color="rgba(255,220,80,0.8)"/><stop offset="100%" stop-color="rgba(255,100,0,0)"/></radialGradient>
</defs>
<ellipse cx="50" cy="94" rx="24" ry="4" fill="rgba(0,0,0,0.38)"/>
<ellipse cx="50" cy="22" rx="12" ry="14" fill="url(#ltr_g)"/>
<path d="M50 6 Q58 14 56 24 Q52 18 50 28 Q48 18 44 24 Q42 14 50 6 Z" fill="url(#ltr_f)"/>
<path d="M50 12 Q54 18 53 24 Q51 20 50 28 Q49 20 47 24 Q46 18 50 12 Z" fill="rgba(255,250,200,0.7)"/>
<rect x="38" y="33" width="24" height="6" rx="2" fill="#606878"/>
<rect x="38" y="33" width="24" height="3" rx="2" fill="#808898"/>
<path d="M40 34 L40 38 M44 34 L44 38 M48 34 L48 38 M52 34 L52 38 M56 34 L56 38 M60 34 L60 38" stroke="rgba(0,0,0,0.3)" stroke-width="1.5" fill="none"/>
<rect x="33" y="38" width="34" height="52" rx="5" fill="url(#ltr_b)"/>
<rect x="34" y="39" width="10" height="50" rx="3" fill="rgba(255,255,255,0.1)"/>
<rect x="34" y="39" width="32" height="4" rx="2" fill="rgba(255,255,255,0.15)"/>
<rect x="37" y="52" width="26" height="20" rx="2" fill="rgba(0,0,0,0.2)"/>
<rect x="39" y="54" width="22" height="2.5" rx="1" fill="rgba(255,255,255,0.3)"/>
<rect x="33" y="86" width="34" height="5" rx="2" fill="#701808"/>
</svg>`,

// ── Misc ─────────────────────────────────────────────────────────────────

money_cash: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="mon_b" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#4a9848"/><stop offset="100%" stop-color="#2c6030"/></linearGradient>
</defs>
<ellipse cx="50" cy="93" rx="36" ry="4.5" fill="rgba(0,0,0,0.35)"/>
<rect x="16" y="20" width="68" height="44" rx="3" fill="#28602a" transform="rotate(-4 50 42)"/>
<rect x="16" y="22" width="68" height="44" rx="3" fill="#336633" transform="rotate(-1.5 50 44)"/>
<rect x="14" y="26" width="72" height="44" rx="3" fill="url(#mon_b)"/>
<rect x="17" y="29" width="66" height="38" rx="2" fill="none" stroke="rgba(255,255,255,0.15)" stroke-width="1.5"/>
<ellipse cx="50" cy="48" rx="14" ry="16" fill="rgba(0,0,0,0.25)"/>
<ellipse cx="50" cy="48" rx="11" ry="13" fill="#3a7840"/>
<text x="50" y="54" text-anchor="middle" font-size="18" font-weight="800" fill="rgba(255,255,255,0.85)" font-family="serif">$</text>
<text x="20" y="38" font-size="9" font-weight="700" fill="rgba(255,255,255,0.6)" font-family="sans-serif">100</text>
<text x="68" y="66" font-size="9" font-weight="700" fill="rgba(255,255,255,0.6)" font-family="sans-serif">100</text>
<path d="M17 34 L83 34 M17 62 L83 62" stroke="rgba(255,255,255,0.1)" stroke-width="0.8" fill="none"/>
</svg>`,

id_card: `<svg viewBox="0 0 100 50" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="idc_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#2460a8"/><stop offset="100%" stop-color="#103a70"/></linearGradient>
</defs>
<ellipse cx="50" cy="47" rx="44" ry="3" fill="rgba(0,0,0,0.35)"/>
<rect x="5" y="5" width="90" height="38" rx="4" fill="url(#idc_b)"/>
<rect x="5" y="5" width="90" height="8" rx="4" fill="#1a4f8a"/>
<rect x="5" y="5" width="90" height="4" rx="3" fill="rgba(255,255,255,0.12)"/>
<rect x="10" y="6" width="10" height="6" rx="1" fill="#c82020"/>
<rect x="10" y="6" width="10" height="2" rx="1" fill="#e03030"/>
<rect x="24" y="7" width="30" height="2.5" rx="1" fill="rgba(255,255,255,0.7)"/>
<rect x="10" y="16" width="20" height="22" rx="2" fill="#1a3660"/>
<rect x="11" y="17" width="18" height="16" rx="1" fill="#1e4070"/>
<circle cx="20" cy="23" r="4" fill="#2860a0"/>
<path d="M12 34 Q12 29 20 29 Q28 29 28 34 Z" fill="#2860a0"/>
<rect x="35" y="17" width="54" height="3" rx="1.5" fill="rgba(255,255,255,0.7)"/>
<rect x="35" y="23" width="40" height="2.5" rx="1" fill="rgba(255,255,255,0.5)"/>
<rect x="35" y="28" width="48" height="2.5" rx="1" fill="rgba(255,255,255,0.4)"/>
<rect x="35" y="33" width="34" height="2.5" rx="1" fill="rgba(255,255,255,0.4)"/>
<rect x="5" y="40" width="90" height="3" rx="0" fill="rgba(0,0,0,0.25)"/>
<rect x="8" y="40.5" width="84" height="2" rx="0" fill="rgba(255,255,255,0.15)"/>
</svg>`,

key: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="key_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#d8a838"/><stop offset="100%" stop-color="#987020"/></linearGradient>
  <radialGradient id="key_r" cx="40%" cy="35%"><stop offset="0%" stop-color="#f0d060"/><stop offset="100%" stop-color="#a07820"/></radialGradient>
</defs>
<ellipse cx="50" cy="94" rx="26" ry="4" fill="rgba(0,0,0,0.38)"/>
<circle cx="36" cy="32" r="18" fill="url(#key_b)" stroke="#806018" stroke-width="1"/>
<circle cx="36" cy="32" r="11" fill="#181a10"/>
<circle cx="36" cy="32" r="8" fill="url(#key_r)" opacity="0.5"/>
<ellipse cx="30" cy="26" rx="5" ry="3" fill="rgba(255,255,255,0.2)" transform="rotate(-20 30 26)"/>
<rect x="34" y="48" width="8" height="40" rx="2" fill="url(#key_b)"/>
<rect x="35" y="48" width="6" height="3" fill="rgba(255,255,255,0.15)"/>
<rect x="42" y="56" width="8" height="4" rx="1" fill="url(#key_b)"/>
<rect x="42" y="66" width="6" height="4" rx="1" fill="url(#key_b)"/>
<rect x="42" y="75" width="8" height="4" rx="1" fill="url(#key_b)"/>
<circle cx="36" cy="32" r="5" fill="none" stroke="#806018" stroke-width="2"/>
<circle cx="36" cy="32" r="3" fill="#0c0e08"/>
<rect x="35" y="50" width="2" height="36" rx="1" fill="rgba(255,255,255,0.12)"/>
</svg>`,

ammo_9mm: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="amm_c" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#d8a838"/><stop offset="100%" stop-color="#906820"/></linearGradient>
  <linearGradient id="amm_t" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#c8c0b0"/><stop offset="100%" stop-color="#a09888"/></linearGradient>
</defs>
<ellipse cx="50" cy="94" rx="38" ry="4" fill="rgba(0,0,0,0.35)"/>
<rect x="18" y="54" width="10" height="24" rx="2" fill="url(#amm_c)"/>
<path d="M18 54 Q23 44 28 54 Z" fill="url(#amm_t)"/>
<rect x="33" y="56" width="10" height="22" rx="2" fill="url(#amm_c)"/>
<path d="M33 56 Q38 46 43 56 Z" fill="url(#amm_t)"/>
<rect x="48" y="54" width="10" height="24" rx="2" fill="url(#amm_c)"/>
<path d="M48 54 Q53 44 58 54 Z" fill="url(#amm_t)"/>
<rect x="63" y="56" width="10" height="22" rx="2" fill="url(#amm_c)"/>
<path d="M63 56 Q68 46 73 56 Z" fill="url(#amm_t)"/>
<rect x="10" y="60" width="12" height="26" rx="2.5" fill="url(#amm_c)"/>
<path d="M10 60 Q16 48 22 60 Z" fill="url(#amm_t)"/>
<rect x="26" y="62" width="12" height="24" rx="2.5" fill="url(#amm_c)"/>
<path d="M26 62 Q32 50 38 62 Z" fill="url(#amm_t)"/>
<rect x="42" y="60" width="12" height="26" rx="2.5" fill="url(#amm_c)"/>
<path d="M42 60 Q48 48 54 60 Z" fill="url(#amm_t)"/>
<rect x="58" y="62" width="12" height="24" rx="2.5" fill="url(#amm_c)"/>
<path d="M58 62 Q64 50 70 62 Z" fill="url(#amm_t)"/>
<rect x="74" y="60" width="12" height="26" rx="2.5" fill="url(#amm_c)"/>
<path d="M74 60 Q80 48 86 60 Z" fill="url(#amm_t)"/>
</svg>`,

note: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="nte_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#f4f0e4"/><stop offset="100%" stop-color="#ddd8c4"/></linearGradient>
</defs>
<ellipse cx="50" cy="94" rx="30" ry="4" fill="rgba(0,0,0,0.35)"/>
<rect x="20" y="16" width="62" height="72" rx="3" fill="rgba(0,0,0,0.2)" transform="rotate(4 50 52)"/>
<rect x="16" y="10" width="62" height="78" rx="3" fill="url(#nte_b)" transform="rotate(-2 50 50)"/>
<path d="M62 10 L78 10 L78 24 Z" fill="rgba(0,0,0,0.1)" transform="rotate(-2 50 50)"/>
<path d="M62 10 L78 24 L62 24 Z" fill="#e0dac8" transform="rotate(-2 50 50)"/>
<rect x="24" y="30" width="44" height="2" rx="1" fill="#b0a890" transform="rotate(-2 50 50)"/>
<rect x="24" y="37" width="40" height="2" rx="1" fill="#b0a890" transform="rotate(-2 50 50)"/>
<rect x="24" y="44" width="44" height="2" rx="1" fill="#b0a890" transform="rotate(-2 50 50)"/>
<rect x="24" y="51" width="36" height="2" rx="1" fill="#b0a890" transform="rotate(-2 50 50)"/>
<rect x="24" y="58" width="42" height="2" rx="1" fill="#b0a890" transform="rotate(-2 50 50)"/>
<rect x="24" y="20" width="44" height="4" rx="1.5" fill="#8090a8" opacity="0.5" transform="rotate(-2 50 50)"/>
</svg>`,

evidence_bag: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="evb_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="rgba(240,220,80,0.7)"/><stop offset="100%" stop-color="rgba(200,180,40,0.6)"/></linearGradient>
</defs>
<ellipse cx="50" cy="94" rx="34" ry="4" fill="rgba(0,0,0,0.35)"/>
<rect x="14" y="24" width="72" height="64" rx="3" fill="url(#evb_b)" stroke="rgba(200,180,40,0.8)" stroke-width="1.5"/>
<rect x="14" y="24" width="72" height="12" rx="3" fill="#d8b818"/>
<rect x="14" y="24" width="72" height="5" rx="3" fill="#e8c830"/>
<rect x="18" y="27" width="44" height="2" rx="1" fill="rgba(255,255,255,0.6)"/>
<rect x="18" y="31" width="30" height="2" rx="1" fill="rgba(255,255,255,0.4)"/>
<rect x="14" y="35" width="72" height="3" rx="0" fill="rgba(180,160,20,0.8)"/>
<rect x="22" y="48" width="56" height="28" rx="2" fill="rgba(255,255,255,0.7)"/>
<rect x="24" y="51" width="52" height="3" rx="1" fill="#806010"/>
<rect x="24" y="57" width="40" height="2" rx="1" fill="#a08020"/>
<rect x="24" y="62" width="46" height="2" rx="1" fill="#a08020"/>
<rect x="24" y="67" width="34" height="2" rx="1" fill="#a08020"/>
</svg>`,

// ── Çantalar ─────────────────────────────────────────────────────────────

backpack_small: `<svg viewBox="0 0 150 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="bps_b" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#5a7848"/><stop offset="100%" stop-color="#384a2c"/></linearGradient>
  <linearGradient id="bps_p" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#4a6438"/><stop offset="100%" stop-color="#2e4020"/></linearGradient>
</defs>
<ellipse cx="75" cy="92" rx="50" ry="5" fill="rgba(0,0,0,0.35)"/>
<rect x="26" y="18" width="98" height="70" rx="10" fill="url(#bps_b)"/>
<rect x="27" y="19" width="14" height="68" rx="7" fill="rgba(255,255,255,0.06)"/>
<rect x="28" y="19" width="94" height="5" rx="4" fill="rgba(255,255,255,0.1)"/>
<path d="M58 10 Q75 6 92 10 L92 18 Q75 14 58 18 Z" fill="#486038"/>
<rect x="26" y="22" width="10" height="56" rx="5" fill="#3a5030"/>
<rect x="114" y="22" width="10" height="56" rx="5" fill="#3a5030"/>
<rect x="46" y="36" width="58" height="40" rx="6" fill="url(#bps_p)"/>
<rect x="47" y="37" width="8" height="38" rx="4" fill="rgba(255,255,255,0.05)"/>
<path d="M48 55 Q75 52 102 55" stroke="#2a3820" stroke-width="2.5" fill="none"/>
<circle cx="48" cy="55" r="2.5" fill="#404a30"/>
<path d="M52 66 L52 72 M60 66 L60 72 M68 66 L68 72 M76 66 L76 72 M84 66 L84 72 M92 66 L92 72" stroke="#2a3820" stroke-width="2.5" stroke-linecap="round" fill="none"/>
<path d="M52 66 L92 66 M52 72 L92 72" stroke="#2a3820" stroke-width="1.5" fill="none"/>
</svg>`,

backpack_large: `<svg viewBox="0 0 150 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="bpl_b" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#486090"/><stop offset="100%" stop-color="#283858"/></linearGradient>
  <linearGradient id="bpl_p" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#384e78"/><stop offset="100%" stop-color="#1e2e4a"/></linearGradient>
</defs>
<ellipse cx="75" cy="93" rx="52" ry="4.5" fill="rgba(0,0,0,0.38)"/>
<rect x="20" y="12" width="110" height="76" rx="10" fill="url(#bpl_b)"/>
<rect x="21" y="13" width="16" height="74" rx="8" fill="rgba(255,255,255,0.06)"/>
<rect x="22" y="13" width="106" height="5" rx="4" fill="rgba(255,255,255,0.1)"/>
<path d="M60 6 Q75 2 90 6 L90 12 Q75 8 60 12 Z" fill="#364870"/>
<rect x="20" y="16" width="11" height="62" rx="5.5" fill="#2e3c60"/>
<rect x="119" y="16" width="11" height="62" rx="5.5" fill="#2e3c60"/>
<rect x="30" y="40" width="90" height="5" rx="2.5" fill="#2e3c60"/>
<rect x="72" y="38" width="6" height="9" rx="2" fill="#404e78"/>
<path d="M36 26 Q75 22 114 26" stroke="#1e2840" stroke-width="3" fill="none"/>
<circle cx="36" cy="26" r="3" fill="#303e60"/>
<rect x="36" y="42" width="78" height="38" rx="6" fill="url(#bpl_p)"/>
<path d="M42 60 Q75 57 108 60" stroke="#18202e" stroke-width="2.5" fill="none"/>
<circle cx="42" cy="60" r="2.5" fill="#303e60"/>
<path d="M44 70 L44 76 M52 70 L52 76 M60 70 L60 76 M68 70 L68 76 M76 70 L76 76 M84 70 L84 76 M92 70 L92 76 M100 70 L100 76" stroke="#1e2840" stroke-width="2.5" stroke-linecap="round" fill="none"/>
<path d="M44 70 L100 70 M44 76 L100 76" stroke="#1e2840" stroke-width="1.5" fill="none"/>
</svg>`,

// ── Kıyafetler ───────────────────────────────────────────────────────────

clothing_jacket: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="cjk_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#4a4a5a"/><stop offset="100%" stop-color="#282832"/></linearGradient>
</defs>
<ellipse cx="50" cy="94" rx="36" ry="4" fill="rgba(0,0,0,0.38)"/>
<path d="M6 34 Q6 28 14 26 L30 24 L32 44 L18 52 Q10 50 6 44 Z" fill="url(#cjk_b)"/>
<rect x="6" y="34" width="10" height="18" rx="3" fill="rgba(255,255,255,0.04)"/>
<path d="M94 34 Q94 28 86 26 L70 24 L68 44 L82 52 Q90 50 94 44 Z" fill="url(#cjk_b)"/>
<path d="M28 20 L72 20 L78 26 L76 88 L24 88 L22 26 Z" fill="url(#cjk_b)"/>
<path d="M28 20 L44 20 L40 36 L30 38 L22 26 Z" fill="#383845"/>
<path d="M72 20 L56 20 L60 36 L70 38 L78 26 Z" fill="#383845"/>
<path d="M29 21 L42 21 L38 34" stroke="rgba(255,255,255,0.1)" stroke-width="1" fill="none"/>
<path d="M71 21 L58 21 L62 34" stroke="rgba(255,255,255,0.1)" stroke-width="1" fill="none"/>
<path d="M46 38 L46 86 M54 38 L54 86" stroke="rgba(255,255,255,0.08)" stroke-width="1" fill="none"/>
<circle cx="50" cy="46" r="1.5" fill="rgba(255,255,255,0.2)"/>
<circle cx="50" cy="56" r="1.5" fill="rgba(255,255,255,0.2)"/>
<circle cx="50" cy="66" r="1.5" fill="rgba(255,255,255,0.2)"/>
<circle cx="50" cy="76" r="1.5" fill="rgba(255,255,255,0.2)"/>
<rect x="26" y="58" width="18" height="14" rx="3" fill="rgba(0,0,0,0.2)"/>
<rect x="56" y="58" width="18" height="14" rx="3" fill="rgba(0,0,0,0.2)"/>
<rect x="7" y="46" width="10" height="5" rx="2" fill="#303040"/>
<rect x="83" y="46" width="10" height="5" rx="2" fill="#303040"/>
</svg>`,

clothing_tshirt: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="cts_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#d8dce4"/><stop offset="100%" stop-color="#b0b4bc"/></linearGradient>
</defs>
<ellipse cx="50" cy="94" rx="34" ry="4" fill="rgba(0,0,0,0.3)"/>
<path d="M8 36 Q8 28 16 26 L32 24 L32 42 L14 48 Q8 46 8 40 Z" fill="url(#cts_b)"/>
<path d="M92 36 Q92 28 84 26 L68 24 L68 42 L86 48 Q92 46 92 40 Z" fill="url(#cts_b)"/>
<path d="M30 20 L70 20 L74 26 L74 88 L26 88 L26 26 Z" fill="url(#cts_b)"/>
<path d="M36 20 Q50 16 64 20 Q60 28 50 28 Q40 28 36 20 Z" fill="#c8ccd4"/>
<path d="M30 22 Q50 18 70 22 L70 26 Q50 22 30 26 Z" fill="rgba(255,255,255,0.18)"/>
<path d="M50 30 L50 86" stroke="rgba(0,0,0,0.07)" stroke-width="1.2" fill="none"/>
<rect x="9" y="42" width="9" height="6" rx="2" fill="rgba(0,0,0,0.1)"/>
<rect x="82" y="42" width="9" height="6" rx="2" fill="rgba(0,0,0,0.1)"/>
<rect x="26" y="84" width="48" height="4" rx="2" fill="rgba(0,0,0,0.1)"/>
</svg>`,

clothing_armor: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="car_b" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#3e4e3a"/><stop offset="100%" stop-color="#242e20"/></linearGradient>
  <linearGradient id="car_p" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#4a5a44"/><stop offset="100%" stop-color="#303a2c"/></linearGradient>
</defs>
<ellipse cx="50" cy="94" rx="36" ry="4" fill="rgba(0,0,0,0.38)"/>
<path d="M8 28 Q8 20 18 18 L30 18 L32 34 L18 40 Q8 38 8 32 Z" fill="url(#car_b)"/>
<path d="M92 28 Q92 20 82 18 L70 18 L68 34 L82 40 Q92 38 92 32 Z" fill="url(#car_b)"/>
<path d="M28 16 L72 16 L76 22 L76 84 L24 84 L24 22 Z" fill="url(#car_b)"/>
<rect x="30" y="24" width="16" height="30" rx="4" fill="url(#car_p)"/>
<rect x="54" y="24" width="16" height="30" rx="4" fill="url(#car_p)"/>
<circle cx="36" cy="30" r="1.5" fill="rgba(255,255,255,0.15)"/><circle cx="42" cy="30" r="1.5" fill="rgba(255,255,255,0.15)"/>
<circle cx="60" cy="30" r="1.5" fill="rgba(255,255,255,0.15)"/><circle cx="66" cy="30" r="1.5" fill="rgba(255,255,255,0.15)"/>
<rect x="24" y="58" width="8" height="22" rx="3" fill="#2e3828"/>
<rect x="68" y="58" width="8" height="22" rx="3" fill="#2e3828"/>
<path d="M30 16 L46 16 L44 26 L36 28 L26 22 Z" fill="#303a2c"/>
<path d="M70 16 L54 16 L56 26 L64 28 L74 22 Z" fill="#303a2c"/>
<rect x="46" y="24" width="8" height="56" rx="2" fill="#282e24"/>
<circle cx="50" cy="36" r="2" fill="#404a3c"/>
<circle cx="50" cy="46" r="2" fill="#404a3c"/>
<circle cx="50" cy="56" r="2" fill="#404a3c"/>
<rect x="28" y="58" width="18" height="14" rx="2" fill="#303c28"/>
<rect x="54" y="58" width="18" height="14" rx="2" fill="#303c28"/>
</svg>`,

clothing_pants: `<svg viewBox="0 0 67 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="cpn_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#3a5880"/><stop offset="100%" stop-color="#203450"/></linearGradient>
</defs>
<ellipse cx="33" cy="95" rx="28" ry="3.5" fill="rgba(0,0,0,0.38)"/>
<rect x="8" y="8" width="51" height="10" rx="3" fill="#1e2e40"/>
<rect x="8" y="8" width="51" height="4" rx="2" fill="rgba(255,255,255,0.1)"/>
<rect x="15" y="8" width="3" height="7" rx="1" fill="#1a2838"/>
<rect x="26" y="8" width="3" height="7" rx="1" fill="#1a2838"/>
<rect x="38" y="8" width="3" height="7" rx="1" fill="#1a2838"/>
<rect x="49" y="8" width="3" height="7" rx="1" fill="#1a2838"/>
<rect x="30" y="12" width="7" height="12" rx="1" fill="#1a2838"/>
<path d="M8 18 L32 18 L28 90 L8 90 Q6 90 6 86 L6 22 Q6 18 8 18 Z" fill="url(#cpn_b)"/>
<path d="M59 18 L35 18 L39 90 L59 90 Q61 90 61 86 L61 22 Q61 18 59 18 Z" fill="url(#cpn_b)"/>
<path d="M8 18 L32 18 L34 42 L35 18 L59 18" stroke="rgba(0,0,0,0.2)" stroke-width="1.5" fill="none"/>
<path d="M10 22 Q12 18 22 20 L20 34 Q12 36 10 32 Z" fill="rgba(0,0,0,0.15)"/>
<path d="M57 22 Q55 18 45 20 L47 34 Q55 36 57 32 Z" fill="rgba(0,0,0,0.15)"/>
<rect x="8" y="54" width="22" height="16" rx="3" fill="rgba(0,0,0,0.15)"/>
<rect x="37" y="54" width="22" height="16" rx="3" fill="rgba(0,0,0,0.15)"/>
<rect x="7" y="86" width="20" height="5" rx="2" fill="#1e2e40"/>
<rect x="40" y="86" width="20" height="5" rx="2" fill="#1e2e40"/>
</svg>`,

clothing_shoes: `<svg viewBox="0 0 100 50" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="csh_b" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#282828"/><stop offset="100%" stop-color="#181818"/></linearGradient>
  <linearGradient id="csh_s" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#e0e0e0"/><stop offset="100%" stop-color="#b0b0b0"/></linearGradient>
</defs>
<ellipse cx="50" cy="47" rx="44" ry="3" fill="rgba(0,0,0,0.38)"/>
<path d="M5 38 L72 36 Q88 36 92 40 L90 44 Q80 46 60 46 L5 44 Z" fill="url(#csh_s)"/>
<rect x="5" y="42" width="87" height="3" rx="1" fill="#c0c0c0"/>
<path d="M8 18 Q8 10 18 8 L52 8 Q68 8 76 16 Q82 24 82 34 L82 38 L5 40 L5 34 Q5 24 8 18 Z" fill="url(#csh_b)"/>
<path d="M28 8 L28 30 Q28 36 34 36 L42 36 Q48 36 48 30 L48 8 Z" fill="#202020"/>
<path d="M29 14 L47 14 M29 18 L47 18 M30 22 L46 22 M30 26 L46 26 M31 30 L45 30" stroke="rgba(255,255,255,0.5)" stroke-width="1.5" fill="none"/>
<path d="M55 18 Q72 14 80 24 Q72 28 55 26 Z" fill="rgba(255,255,255,0.1)" stroke="rgba(255,255,255,0.15)" stroke-width="0.8"/>
<path d="M18 10 Q48 7 70 14 L68 16 Q48 10 18 12 Z" fill="rgba(255,255,255,0.1)"/>
</svg>`,

clothing_cap: `<svg viewBox="0 0 100 50" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="ccp_b" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#364060"/><stop offset="100%" stop-color="#1e2840"/></linearGradient>
</defs>
<ellipse cx="50" cy="47" rx="44" ry="3" fill="rgba(0,0,0,0.35)"/>
<path d="M6 32 L54 30 L74 34 Q66 40 32 40 Q10 40 6 34 Z" fill="#282e38"/>
<path d="M6 32 L54 30 L74 34 L72 35 L54 31 L7 33 Z" fill="rgba(255,255,255,0.07)"/>
<path d="M14 32 Q14 8 50 6 Q78 6 78 22 L76 32 Z" fill="url(#ccp_b)"/>
<path d="M50 8 L50 32 M32 10 L24 32 M68 10 L76 32" stroke="rgba(0,0,0,0.2)" stroke-width="1" fill="none"/>
<path d="M14 30 Q14 32 50 32 Q78 32 78 30" stroke="rgba(0,0,0,0.25)" stroke-width="2.5" fill="none"/>
<circle cx="50" cy="8" r="3" fill="#2a3450"/>
<path d="M38 18 Q50 14 62 18 Q62 24 50 26 Q38 24 38 18 Z" fill="rgba(0,0,0,0.2)"/>
<path d="M34 12 Q50 8 66 12 L64 14 Q50 10 36 14 Z" fill="rgba(255,255,255,0.12)"/>
</svg>`,

clothing_glasses: `<svg viewBox="0 0 100 50" xmlns="http://www.w3.org/2000/svg">
<defs>
  <radialGradient id="cgl_l" cx="35%" cy="35%"><stop offset="0%" stop-color="rgba(120,180,255,0.35)"/><stop offset="100%" stop-color="rgba(60,100,200,0.15)"/></radialGradient>
</defs>
<ellipse cx="50" cy="46" rx="44" ry="3.5" fill="rgba(0,0,0,0.35)"/>
<path d="M8 24 L22 22" stroke="#1a1a1a" stroke-width="3.5" stroke-linecap="round"/>
<path d="M92 24 L78 22" stroke="#1a1a1a" stroke-width="3.5" stroke-linecap="round"/>
<circle cx="30" cy="22" r="16" fill="url(#cgl_l)" stroke="#1a1a1a" stroke-width="3.5"/>
<circle cx="70" cy="22" r="16" fill="url(#cgl_l)" stroke="#1a1a1a" stroke-width="3.5"/>
<path d="M46 20 Q50 17 54 20" stroke="#1a1a1a" stroke-width="3.5" fill="none" stroke-linecap="round"/>
<ellipse cx="23" cy="15" rx="4" ry="3" fill="rgba(255,255,255,0.25)" transform="rotate(-15 23 15)"/>
<ellipse cx="63" cy="15" rx="4" ry="3" fill="rgba(255,255,255,0.25)" transform="rotate(-15 63 15)"/>
<circle cx="30" cy="22" r="14" fill="none" stroke="rgba(255,255,255,0.08)" stroke-width="1"/>
<circle cx="70" cy="22" r="14" fill="none" stroke="rgba(255,255,255,0.08)" stroke-width="1"/>
</svg>`,

clothing_mask: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="cms_b" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#404850"/><stop offset="100%" stop-color="#282e36"/></linearGradient>
</defs>
<ellipse cx="50" cy="94" rx="34" ry="4" fill="rgba(0,0,0,0.38)"/>
<path d="M14 30 Q6 30 6 40 Q6 50 14 52" stroke="#2a3038" stroke-width="4" fill="none" stroke-linecap="round"/>
<path d="M86 30 Q94 30 94 40 Q94 50 86 52" stroke="#2a3038" stroke-width="4" fill="none" stroke-linecap="round"/>
<path d="M14 20 Q14 12 50 10 Q86 12 86 20 L88 52 Q88 72 50 76 Q12 72 12 52 Z" fill="url(#cms_b)"/>
<rect x="36" y="18" width="28" height="5" rx="2.5" fill="#505860"/>
<rect x="38" y="19" width="24" height="2" rx="1" fill="rgba(255,255,255,0.15)"/>
<path d="M14 32 Q50 28 86 32 M14 40 Q50 36 86 40 M14 48 Q50 44 86 48 M14 56 Q50 52 86 56" stroke="rgba(255,255,255,0.06)" stroke-width="1.5" fill="none"/>
<circle cx="50" cy="56" r="8" fill="#303840"/>
<circle cx="50" cy="56" r="6" fill="#282e36"/>
<circle cx="50" cy="56" r="3" fill="#1e2428"/>
<path d="M20 16 Q50 12 80 16 L80 20 Q50 16 20 20 Z" fill="rgba(255,255,255,0.08)"/>
</svg>`,

clothing_gloves: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="cgv_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#3a3f48"/><stop offset="100%" stop-color="#22252c"/></linearGradient>
</defs>
<ellipse cx="50" cy="94" rx="34" ry="4" fill="rgba(0,0,0,0.38)"/>
<path d="M22 52 L22 82 Q22 88 30 88 L70 88 Q78 88 78 82 L78 52 Z" fill="url(#cgv_b)"/>
<rect x="22" y="76" width="56" height="12" rx="4" fill="#1e2228"/>
<rect x="24" y="77" width="52" height="4" rx="2" fill="rgba(255,255,255,0.07)"/>
<rect x="28" y="48" width="10" height="8" rx="2" fill="#505864"/>
<rect x="42" y="44" width="10" height="10" rx="2" fill="#505864"/>
<rect x="56" y="44" width="10" height="10" rx="2" fill="#505864"/>
<rect x="66" y="48" width="10" height="8" rx="2" fill="#505864"/>
<path d="M22 52 L22 36 Q22 30 28 30 L34 30 Q38 30 38 36 L38 52 Z" fill="url(#cgv_b)"/>
<path d="M38 52 L38 28 Q38 22 44 22 L50 22 Q56 22 56 28 L56 52 Z" fill="url(#cgv_b)"/>
<path d="M56 52 L56 22 Q56 16 62 16 L68 16 Q74 16 74 22 L74 52 Z" fill="url(#cgv_b)"/>
<path d="M22 54 Q14 52 10 44 Q8 36 14 32 Q18 28 24 34 L24 54 Z" fill="url(#cgv_b)"/>
<rect x="30" y="78" width="40" height="8" rx="2" fill="#2a2f38"/>
</svg>`,

clothing_watch: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="cwt_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#c8a030"/><stop offset="100%" stop-color="#806010"/></linearGradient>
  <radialGradient id="cwt_f" cx="40%" cy="35%"><stop offset="0%" stop-color="#2a2a2a"/><stop offset="100%" stop-color="#0a0a0a"/></radialGradient>
</defs>
<ellipse cx="50" cy="93" rx="28" ry="4" fill="rgba(0,0,0,0.38)"/>
<rect x="36" y="8" width="28" height="26" rx="6" fill="#2a2020"/>
<rect x="44" y="12" width="12" height="2" rx="1" fill="rgba(0,0,0,0.4)"/>
<rect x="44" y="16" width="12" height="2" rx="1" fill="rgba(0,0,0,0.4)"/>
<rect x="44" y="20" width="12" height="2" rx="1" fill="rgba(0,0,0,0.4)"/>
<rect x="36" y="66" width="28" height="26" rx="6" fill="#2a2020"/>
<rect x="44" y="68" width="12" height="2" rx="1" fill="rgba(0,0,0,0.4)"/>
<rect x="44" y="72" width="12" height="2" rx="1" fill="rgba(0,0,0,0.4)"/>
<rect x="44" y="76" width="12" height="2" rx="1" fill="rgba(0,0,0,0.4)"/>
<circle cx="50" cy="50" r="22" fill="url(#cwt_b)"/>
<circle cx="50" cy="50" r="19" fill="url(#cwt_f)"/>
<path d="M34 40 Q36 32 44 30 Q34 38 34 50 Z" fill="rgba(255,255,255,0.05)"/>
<rect x="49" y="30" width="2" height="4" rx="1" fill="rgba(255,255,255,0.6)"/>
<rect x="49" y="66" width="2" height="4" rx="1" fill="rgba(255,255,255,0.6)"/>
<rect x="31" y="49" width="4" height="2" rx="1" fill="rgba(255,255,255,0.6)"/>
<rect x="65" y="49" width="4" height="2" rx="1" fill="rgba(255,255,255,0.6)"/>
<rect x="49.5" y="34" width="1.5" height="14" rx="0.75" fill="rgba(255,255,255,0.85)"/>
<rect x="49.5" y="50" width="1.5" height="12" rx="0.75" fill="rgba(255,255,255,0.7)" transform="rotate(60 50 50)"/>
<rect x="71" y="47" width="5" height="6" rx="1.5" fill="url(#cwt_b)"/>
<rect x="58" y="47" width="8" height="6" rx="1" fill="#1a2030"/>
<rect x="59" y="48" width="6" height="4" rx="0.5" fill="#e8f0ff" opacity="0.9"/>
</svg>`,

clothing_chain: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="cch_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#e8d060"/><stop offset="100%" stop-color="#a89020"/></linearGradient>
</defs>
<ellipse cx="50" cy="93" rx="28" ry="4" fill="rgba(0,0,0,0.38)"/>
<path d="M18 30 Q18 14 50 12 Q82 14 82 30 L82 40 Q82 54 50 56 Q18 54 18 40 Z" fill="none" stroke="url(#cch_b)" stroke-width="5" stroke-linecap="round"/>
<path d="M18 30 Q18 14 50 12 Q82 14 82 30 L82 40 Q82 54 50 56 Q18 54 18 40 Z" fill="none" stroke="rgba(0,0,0,0.25)" stroke-width="2" stroke-dasharray="6 4"/>
<path d="M20 30 Q20 16 50 14 Q80 16 80 30 L80 40 Q80 52 50 54" stroke="rgba(255,255,255,0.3)" stroke-width="1.5" fill="none"/>
<path d="M50 56 L50 72" stroke="url(#cch_b)" stroke-width="3.5" stroke-linecap="round"/>
<path d="M50 72 L44 80 L50 90 L56 80 Z" fill="url(#cch_b)"/>
<path d="M50 74 L45 81 L50 88 L55 81 Z" fill="rgba(255,255,255,0.15)"/>
<circle cx="48" cy="76" r="1.5" fill="rgba(255,255,255,0.4)"/>
</svg>`,

clothing_bracelet: `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs>
  <linearGradient id="cbr_b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#c8c8d0"/><stop offset="100%" stop-color="#909098"/></linearGradient>
</defs>
<ellipse cx="50" cy="93" rx="30" ry="4" fill="rgba(0,0,0,0.38)"/>
<ellipse cx="50" cy="52" rx="30" ry="22" fill="none" stroke="url(#cbr_b)" stroke-width="10"/>
<ellipse cx="50" cy="52" rx="30" ry="22" fill="none" stroke="rgba(255,255,255,0.2)" stroke-width="2"/>
<circle cx="50" cy="30" r="7" fill="url(#cbr_b)" stroke="rgba(0,0,0,0.2)" stroke-width="1"/>
<circle cx="50" cy="30" r="4" fill="rgba(255,255,255,0.2)"/>
<circle cx="48" cy="28" r="1.5" fill="rgba(255,255,255,0.5)"/>
<rect x="44" y="71" width="12" height="6" rx="2" fill="#808898"/>
<rect x="45" y="72" width="10" height="3" rx="1" fill="rgba(255,255,255,0.2)"/>
<path d="M24 44 Q28 30 50 28 Q72 30 76 44" stroke="rgba(255,255,255,0.25)" stroke-width="2" fill="none"/>
</svg>`,

};

// İsim ailesine göre siluet fallback'i — 2 harfli jenerik kutudan önce denenir,
// böylece tanımlı ikonu olmayan yeni silah/mermi/kıyafet itemleri bile
// anlamlı bir görselle gelir.
const FAMILY_FALLBACKS = [
    ['ammo_',       'ammo_9mm'],
    ['weapon_',     'weapon_pistol'],
    ['clothing_',   'clothing_jacket'],
    ['backpack_',   'backpack_small'],
    ['document_',   'note'],
    ['license_',    'id_card'],
    ['vehicle_key', 'key'],
    ['keycard',     'key'],
];

// Eşleşmeyen isimler için ürettiğimiz SVG'yi isme göre ÖNBELLEKLER (perf):
// önceden Math.random() ile her çağrıda YENİ bir gradient id üretiliyordu —
// renderInventory() her mutasyonda TÜM item katmanını yeniden kurduğundan
// (bkz. app.js), aynı eşleşmeyen item her render'da sıfırdan string üretip
// parse ettiriyordu. Gradient id zaten yalnız kendi <svg>'si içinde çözülüyor
// (ayrı <svg> elemanları arasında çakışma riski yok), bu yüzden isme sabit bir
// id yeterli — tekrar üretmeye gerek yok.
const fallbackIconCache = {};

function iconFor(name, label) {
    if (ICONS[name]) return ICONS[name];
    for (const [prefix, fallbackKey] of FAMILY_FALLBACKS) {
        if (name.startsWith(prefix) && ICONS[fallbackKey]) return ICONS[fallbackKey];
    }
    if (fallbackIconCache[name]) return fallbackIconCache[name];
    const init = (label || name || '?').trim().slice(0, 2).toUpperCase();
    const uid = name.replace(/[^a-zA-Z0-9]/g, '').slice(0, 8) || 'x';
    const svg = `<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
<defs><linearGradient id="fb_${uid}" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#3a4050"/><stop offset="100%" stop-color="#22262e"/></linearGradient></defs>
<rect x="4" y="4" width="92" height="92" rx="8" fill="url(#fb_${uid})"/>
<rect x="4" y="4" width="92" height="10" rx="6" fill="rgba(255,255,255,0.06)"/>
<text x="50" y="60" text-anchor="middle" font-size="36" font-weight="700" fill="#8090a8" font-family="'Segoe UI',sans-serif">${init}</text>
</svg>`;
    fallbackIconCache[name] = svg;
    return svg;
}
