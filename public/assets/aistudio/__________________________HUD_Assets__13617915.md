# پکیج اسست‌های خام HUD (تم کویر و کاوشگری)

در این فایل، تمامی اجزای رابط کاربری طراحی شده در تصویر قبلی به صورت **کدهای خام SVG** (با پس‌زمینه شفاف و مقیاس‌پذیر) قرار گرفته‌اند. می‌توانید این کدها را مستقیماً در فایل‌هایی با پسوند `.svg` ذخیره کنید و در نرم‌افزارهای گرافیکی (مثل Figma, Illustrator) یا موتورهای بازی‌سازی (Unity, Unreal, Godot) استفاده نمایید.

---

## ۱. قطب‌نما و نقشه (Map & Compass Frame)
قاب برنزی با سبک اسطرلاب و کاوشگری برای نمایش مینی‌مپ:

```svg
<svg width="200" height="200" viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <radialGradient id="bronzeGrad" cx="50%" cy="50%" r="50%">
      <stop offset="70%" stop-color="#8C6D3F"/>
      <stop offset="90%" stop-color="#5C4422"/>
      <stop offset="100%" stop-color="#3B2A12"/>
    </radialGradient>
  </defs>
  <!-- حلقه بیرونی برنزی -->
  <circle cx="100" cy="100" r="95" fill="url(#bronzeGrad)" stroke="#2A1D0B" stroke-width="4"/>
  <!-- حلقه داخلی و مدرج -->
  <circle cx="100" cy="100" r="80" fill="rgba(20, 15, 10, 0.75)" stroke="#C5A059" stroke-width="2" stroke-dasharray="4 4"/>
  <!-- نشانگر جهت (فلش مرکزی) -->
  <polygon points="100,75 90,115 100,108 110,115" fill="#D9534F" stroke="#FFF" stroke-width="1.5"/>
  <!-- برچسب پایین -->
  <rect x="65" y="162" width="70" height="24" rx="12" fill="#2A1D0B" stroke="#C5A059" stroke-width="1.5"/>
</svg>
```

---

## ۲. نوار مقصد (Destination Parchment Banner)
کادر کاغذ پوستی فرسوده برای نمایش مسیر و مسافت تا کمپ:

```svg
<svg width="450" height="80" viewBox="0 0 450 80" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="parchmentGrad" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="#C29B61"/>
      <stop offset="50%" stop-color="#A67B43"/>
      <stop offset="100%" stop-color="#7A5427"/>
    </linearGradient>
  </defs>
  <!-- بدنه کاغذ پوستی با لبه‌های نامنظم -->
  <path d="M15,10 Q50,5 100,12 T225,8 T350,12 T435,10 L440,35 L432,65 Q350,72 225,68 T15,65 L8,40 Z" 
        fill="url(#parchmentGrad)" stroke="#4A3214" stroke-width="3"/>
  <!-- خط پیشرفت مسیر -->
  <line x1="60" y1="50" x2="390" y2="50" stroke="#4A3214" stroke-width="3" stroke-linecap="round"/>
  <!-- آیکون هدف (لوزی نارنجی) -->
  <polygon points="360,42 368,50 360,58 352,50" fill="#E85D2A" stroke="#FFF" stroke-width="1.5"/>
</svg>
```

---

## ۳. کیلومترشمار و نشانگر سوخت (Speedometer & Fuel Gauge)
گیج دایره‌ای برنزی و کلاسیک برای سرعت و وضعیت بنزین:

```svg
<svg width="240" height="200" viewBox="0 0 240 200" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <radialGradient id="gaugeBg" cx="50%" cy="50%" r="50%">
      <stop offset="0%" stop-color="#2B231A"/>
      <stop offset="85%" stop-color="#1A140E"/>
      <stop offset="100%" stop-color="#0F0B07"/>
    </radialGradient>
  </defs>
  <!-- گیج فرعی (سمت چپ) -->
  <circle cx="65" cy="95" r="50" fill="url(#gaugeBg)" stroke="#8C6D3F" stroke-width="6"/>
  <!-- گیج اصلی سرعت (سمت راست) -->
  <circle cx="150" cy="100" r="80" fill="url(#gaugeBg)" stroke="#A8864E" stroke-width="8"/>
  <circle cx="150" cy="100" r="70" fill="none" stroke="#C5A059" stroke-width="1.5" stroke-dasharray="2 6"/>
  <!-- گیج کوچک سوخت در پایین گیج اصلی -->
  <path d="M115,145 A45,45 0 0,1 185,145" fill="none" stroke="#5C4422" stroke-width="8" stroke-linecap="round"/>
  <path d="M115,145 A45,45 0 0,1 155,132" fill="none" stroke="#E88D2A" stroke-width="8" stroke-linecap="round"/>
  <!-- عقربه -->
  <line x1="150" y1="100" x2="105" y2="120" stroke="#E85D2A" stroke-width="3" stroke-linecap="round"/>
  <circle cx="150" cy="100" r="6" fill="#C5A059"/>
</svg>
```

---

## ۴. دکمه‌های فرمان چپ و راست (Wooden Steering Buttons)
دکمه‌های چوبی با قاب چرمی و فلزی برای کنترل جهت خودرو:

```svg
<svg width="220" height="100" viewBox="0 0 220 100" xmlns="http://www.w3.org/2000/svg">
  <!-- دکمه چپ -->
  <g transform="translate(10, 10)">
    <rect width="80" height="80" rx="16" fill="#4A3219" stroke="#24170B" stroke-width="4"/>
    <rect x="6" y="6" width="68" height="68" rx="12" fill="none" stroke="#75522E" stroke-width="1.5"/>
    <polygon points="50,25 25,40 50,55" fill="#24170B" stroke="#8C6D3F" stroke-width="2"/>
  </g>
  <!-- دکمه راست -->
  <g transform="translate(110, 10)">
    <rect width="80" height="80" rx="16" fill="#4A3219" stroke="#24170B" stroke-width="4"/>
    <rect x="6" y="6" width="68" height="68" rx="12" fill="none" stroke="#75522E" stroke-width="1.5"/>
    <polygon points="30,25 55,40 30,55" fill="#24170B" stroke="#8C6D3F" stroke-width="2"/>
  </g>
</svg>
```

---

## ۵. پدال‌های گاز، ترمز و اهرم ترمز دستی (Pedals & Handbrake)
اسست‌های فلزی و چرمی برای کنترل سرعت:

```svg
<svg width="260" height="240" viewBox="0 0 260 240" xmlns="http://www.w3.org/2000/svg">
  <!-- اهرم ترمز دستی (بالا) -->
  <g transform="translate(40, 10)">
    <rect x="130" y="0" width="70" height="90" rx="12" fill="#2E241B" stroke="#17110C" stroke-width="3"/>
    <!-- دسته فلزی و چرمی -->
    <path d="M180,45 L110,45" stroke="#8C8C8C" stroke-width="14" stroke-linecap="round"/>
    <rect x="30" y="34" width="90" height="22" rx="8" fill="#5C3A21" stroke="#2E1B0E" stroke-width="2"/>
  </g>

  <!-- پدال ترمز (پایین چپ) -->
  <g transform="translate(60, 140)">
    <rect width="65" height="80" rx="10" fill="#7A7A7A" stroke="#333" stroke-width="3"/>
    <line x1="15" y1="20" x2="50" y2="20" stroke="#333" stroke-width="4" stroke-linecap="round"/>
    <line x1="15" y1="35" x2="50" y2="35" stroke="#333" stroke-width="4" stroke-linecap="round"/>
    <line x1="15" y1="50" x2="50" y2="50" stroke="#333" stroke-width="4" stroke-linecap="round"/>
  </g>

  <!-- پدال گاز (پایین راست) -->
  <g transform="translate(145, 115)">
    <rect width="75" height="110" rx="12" fill="#8F8F8F" stroke="#333" stroke-width="3"/>
    <!-- پیچ‌های گوشه پدال -->
    <circle cx="12" cy="12" r="3" fill="#333"/>
    <circle cx="63" cy="12" r="3" fill="#333"/>
    <circle cx="12" cy="98" r="3" fill="#333"/>
    <circle cx="63" cy="98" r="3" fill="#333"/>
  </g>
</svg>
```

---

## ۶. آیکون‌های تنظیمات و نقشه بزرگ (Top-Left Utility Icons)

```svg
<svg width="110" height="50" viewBox="0 0 110 50" xmlns="http://www.w3.org/2000/svg">
  <!-- دکمه تنظیمات -->
  <rect x="2" y="2" width="46" height="46" rx="10" fill="#36281C" stroke="#8C6D3F" stroke-width="2"/>
  <circle cx="25" cy="25" r="8" fill="none" stroke="#E0C89F" stroke-width="3" stroke-dasharray="4 2"/>
  
  <!-- دکمه نقشه -->
  <rect x="58" y="2" width="46" height="46" rx="10" fill="#36281C" stroke="#8C6D3F" stroke-width="2"/>
  <polygon points="70,15 78,18 85,15 92,18 92,35 85,32 78,35 70,32" fill="none" stroke="#E0C89F" stroke-width="2"/>
</svg>
```

---

## ۷. پالت رنگی پیشنهادی (Color Palette)
برای هماهنگی کامل فونت‌ها و افکت‌های رابط کاربری با این اسست‌ها، از کدهای رنگی زیر استفاده کنید:

* **برنز روشن (حاشیه‌ها و گیج‌ها):** `#C5A059`
* **برنز تیره (پس‌زمینه قاب‌ها):** `#3B2A12`
* **چرم قهوه‌ای (داشبورد و اهرم‌ها):** `#5C3A21`
* **نارنجی کاوشگر (نشانگرها و عقربه‌ها):** `#E85D2A`
* **متن روشن (خوانایی بالا روی پس‌زمینه تیره):** `#F5E6CC`