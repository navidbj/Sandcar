# پکیج اسست‌های سه‌بعدی پیشرفته خودروی آفرود (High-Detail Stylized 3D Assets)

در این نسخه، علاوه بر ظاهر اصلی خودرو، **جزئیات فنی و پنهان** (زیربندی، سیستم تعلیق، تجهیزات بقا در کویر و ریزه‌کاری‌های بدنه) نیز طراحی شده‌اند تا هنگام پرش خودرو از روی تپه‌های شنی یا چرخش دوربین، عمق و واقع‌گرایی بالایی به بازی ببخشند.

---

## ۱. اسکریپت جامع ساخت مدل با جزئیات بالا در Blender (Python)
این اسکریپت تمام قطعات زیر را به صورت مجزا (Modular) می‌سازد تا بتوانید برای هر کدام انیمیشن یا فیزیک مستقل تعریف کنید:

* **زیربندی و سیستم انتقال قدرت:** شاسی نردبانی (Ladder Frame)، اکسل‌های جلو و عقب، دیفرانسیل مرکزی و میل‌گاردان (Driveshaft).
* **سیستم تعلیق:** کمک‌فنرهای تلسکوپی و فنرهای مارپیچ (Coil Springs) در هر چهار چرخ.
* **تجهیزات کویری و آفرود:** اسنورکل (Snorkel) برای جلوگیری از ورود گردوغبار به موتور، آنتن شلاقی بلند، وینچ (Winch) روی سپر جلو، پروژکتورهای سقفی، گالن‌های سوخت با درپوش و تسمه، و تخته نجات شن (Sand Tracks).
* **جزئیات بدنه و چرخ:** گلگیرهای برجسته، آینه‌های جانبی، دستگیره درها، لوله‌های اگزوز و آج‌های برجسته روی لاستیک‌ها.

```python
import bpy
import math

# پاک کردن صحنه فعلی
bpy.ops.wm.read_factory_settings(use_empty=True)

def create_material(name, color, metallic=0.0, roughness=0.6):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = color
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    return mat

# پالت متریال‌های پیشرفته
mat_body = create_material("Car_Orange", (0.85, 0.28, 0.12, 1.0), roughness=0.45)
mat_roof = create_material("Roof_White", (0.92, 0.90, 0.85, 1.0), roughness=0.5)
mat_chassis = create_material("Chassis_DarkMetal", (0.12, 0.12, 0.14, 1.0), metallic=0.8, roughness=0.5)
mat_tire = create_material("Tire_Rubber", (0.07, 0.07, 0.08, 1.0), roughness=0.85)
mat_rim = create_material("Rim_Alloy", (0.55, 0.55, 0.58, 1.0), metallic=0.7, roughness=0.35)
mat_spring = create_material("Suspension_Red", (0.8, 0.15, 0.1, 1.0), metallic=0.5, roughness=0.4)
mat_glass = create_material("Window_Tinted", (0.1, 0.15, 0.18, 1.0), roughness=0.1)
mat_chrome = create_material("Metal_Chrome", (0.8, 0.8, 0.82, 1.0), metallic=0.95, roughness=0.2)
mat_jerrycan = create_material("Jerrycan_Teal", (0.08, 0.48, 0.45, 1.0), roughness=0.5)
mat_crate = create_material("Crate_Wood", (0.72, 0.55, 0.36, 1.0), roughness=0.75)
mat_sandtrack = create_material("SandTrack_Yellow", (0.85, 0.65, 0.1, 1.0), roughness=0.6)
mat_light_front = create_material("Headlight_Glow", (1.0, 0.95, 0.8, 1.0), roughness=0.1)
mat_light_rear = create_material("Taillight_Red", (0.85, 0.05, 0.05, 1.0), roughness=0.2)

def add_box(name, size, location, material, rotation=(0,0,0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    obj.data.materials.append(material)
    return obj

def add_cyl(name, radius, depth, location, material, rotation=(0,0,0), vertices=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(material)
    return obj

# ==========================================
# ۱. زیربندی پنهان (شاسی، اکسل‌ها، دیفرانسیل و اگزوز)
# ==========================================
# ریل‌های شاسی نردبانی
add_box("Chassis_Rail_L", (0.12, 3.5, 0.16), (-0.45, 0, 0.48), mat_chassis)
add_box("Chassis_Rail_R", (0.12, 3.5, 0.16), (0.45, 0, 0.48), mat_chassis)
# اکسل‌های جلو و عقب
add_cyl("Axle_Front", 0.06, 1.8, (0, 1.15, 0.45), mat_chassis, rotation=(0, math.radians(90), 0))
add_cyl("Axle_Rear", 0.06, 1.8, (0, -1.15, 0.45), mat_chassis, rotation=(0, math.radians(90), 0))
# پوسته دیفرانسیل و میل‌گاردان
add_box("Diff_Front", (0.22, 0.25, 0.22), (0.1, 1.15, 0.45), mat_chassis)
add_box("Diff_Rear", (0.24, 0.28, 0.24), (0, -1.15, 0.45), mat_chassis)
add_cyl("Driveshaft", 0.04, 2.2, (0, 0, 0.48), mat_chrome, rotation=(math.radians(90), 0, 0))
# سیستم اگزوز و منبع انبساط
add_box("Exhaust_Muffler", (0.25, 0.6, 0.15), (-0.3, -0.5, 0.42), mat_chrome)
add_cyl("Exhaust_Pipe", 0.035, 1.3, (-0.35, -1.35, 0.38), mat_chrome, rotation=(math.radians(85), 0, 0))

# ==========================================
# ۲. سیستم تعلیق و فنرها (نمایش هنگام پرش)
# ==========================================
wheel_positions = [(-0.95, 1.15, 0.45), (0.95, 1.15, 0.45), (-0.95, -1.15, 0.45), (0.95, -1.15, 0.45)]
for i, (wx, wy, wz) in enumerate(wheel_positions):
    sx = wx * 0.68
    # کمک‌فنر و فنر مارپیچ
    add_cyl(f"Shock_Absorber_{i}", 0.035, 0.45, (sx, wy, 0.65), mat_chrome)
    for coil in range(5):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.07, minor_radius=0.015, location=(sx, wy, 0.52 + coil*0.05))
        t = bpy.context.active_object
        t.name = f"Coil_Spring_{i}_{coil}"
        t.data.materials.append(mat_spring)

# ==========================================
# ۳. بدنه اصلی، گلگیرها و جزئیات کابین
# ==========================================
add_box("Body_Main", (1.76, 3.55, 0.72), (0, 0, 0.85), mat_body)
add_box("Cabin_Top", (1.62, 2.15, 0.68), (0, -0.42, 1.52), mat_body)
add_box("Roof_Panel", (1.68, 2.22, 0.08), (0, -0.42, 1.88), mat_roof)

# گلگیرهای برجسته (Fender Flares)
for wx, wy, _ in wheel_positions:
    fx = wx * 0.94
    add_box(f"Fender_{wx}_{wy}", (0.22, 0.85, 0.12), (fx, wy, 0.95), mat_chassis)

# شیشه‌ها
add_box("Windshield", (1.48, 0.05, 0.52), (0, 0.68, 1.52), mat_glass, rotation=(math.radians(-12), 0, 0))
add_box("Rear_Window", (1.42, 0.05, 0.48), (0, -1.5, 1.52), mat_glass)
add_box("Side_Windows", (1.65, 1.75, 0.46), (0, -0.42, 1.52), mat_glass)

# آینه‌های بغل و دستگیره درها
for side in [-1, 1]:
    add_box(f"Mirror_Arm_{side}", (0.18, 0.04, 0.04), (side * 0.92, 0.55, 1.32), mat_chassis)
    add_box(f"Mirror_Head_{side}", (0.08, 0.12, 0.18), (side * 1.0, 0.52, 1.35), mat_chassis)
    add_box(f"Door_Handle_{side}", (0.04, 0.16, 0.04), (side * 0.89, -0.1, 1.05), mat_chrome)

# ==========================================
# ۴. سپرها، وینچ جلو و چراغ‌ها
# ==========================================
add_box("Front_Bumper", (1.88, 0.25, 0.22), (0, 1.82, 0.55), mat_chassis)
add_box("Bull_Bar", (1.1, 0.08, 0.35), (0, 1.88, 0.78), mat_chassis)
# وینچ (قرقره سیم‌بکسل جلو)
add_cyl("Winch_Drum", 0.08, 0.32, (0, 1.86, 0.68), mat_chrome, rotation=(0, math.radians(90), 0))
# چراغ‌های جلو و خطر عقب
for side in [-1, 1]:
    add_cyl(f"Headlight_{side}", 0.12, 0.06, (side * 0.62, 1.78, 0.92), mat_light_front, rotation=(math.radians(90), 0, 0))
    add_box(f"Taillight_{side}", (0.22, 0.05, 0.16), (side * 0.68, -1.78, 0.88), mat_light_rear)
add_box("Rear_Bumper", (1.88, 0.22, 0.22), (0, -1.82, 0.52), mat_chassis)

# ==========================================
# ۵. تجهیزات تخصصی کویر (اسنورکل، آنتن، باربند)
# ==========================================
# اسنورکل (هواکش سمت راست جلو تا سقف)
add_cyl("Snorkel_Pipe", 0.045, 0.85, (0.88, 0.65, 1.42), mat_chassis)
add_box("Snorkel_Head", (0.12, 0.18, 0.14), (0.88, 0.62, 1.85), mat_chassis)

# آنتن شلاقی بلند عقب
add_cyl("Radio_Antenna", 0.012, 1.4, (-0.78, -1.72, 1.65), mat_chrome)

# باربند سقفی و تجهیزات
add_box("Roof_Rack_Base", (1.45, 1.8, 0.05), (0, -0.4, 1.94), mat_chassis)
# پروژکتورهای سقفی
for px in [-0.45, -0.15, 0.15, 0.45]:
    add_cyl(f"Roof_Light_{px}", 0.07, 0.08, (px, 0.48, 2.02), mat_light_front, rotation=(math.radians(90), 0, 0))

# گالن‌های سوخت و تخته نجات شن
add_box("Jerrycan_1", (0.32, 0.48, 0.24), (-0.42, -0.25, 2.08), mat_jerrycan)
add_box("Jerrycan_2", (0.32, 0.48, 0.24), (-0.05, -0.25, 2.08), mat_jerrycan)
add_box("Cargo_Crate", (0.55, 0.65, 0.22), (0.42, -0.35, 2.07), mat_crate)
add_box("Sand_Track_1", (0.28, 1.1, 0.04), (-0.45, -0.6, 1.98), mat_sandtrack)
add_box("Sand_Track_2", (0.28, 1.1, 0.04), (0.45, -0.6, 1.98), mat_sandtrack)

# ==========================================
# ۶. چرخ‌های آج‌دار آفرود و تایر زاپاس
# ==========================================
def build_offroad_wheel(name, loc, rot=(0, math.radians(90), 0), scale=1.0):
    # بدنه لاستیک
    tire = add_cyl(name + "_Tire", 0.45 * scale, 0.32 * scale, loc, mat_tire, rot, vertices=24)
    # رینگ و پیچ‌ها
    rim = add_cyl(name + "_Rim", 0.24 * scale, 0.34 * scale, loc, mat_rim, rot, vertices=12)
    # آج‌های برجسته دور لاستیک (۱۲ بلوک آج)
    for t in range(12):
        angle = (2 * math.pi / 12) * t
        if rot[1] != 0: # چرخ‌های اصلی
            ty = loc[1] + math.cos(angle) * 0.45 * scale
            tz = loc[2] + math.sin(angle) * 0.45 * scale
            add_box(f"{name}_Tread_{t}", (0.28*scale, 0.08*scale, 0.04*scale), (loc[0], ty, tz), mat_tire, rotation=(-angle, 0, 0))
        else: # لاستیک زاپاس
            tx = loc[0] + math.cos(angle) * 0.45 * scale
            tz = loc[2] + math.sin(angle) * 0.45 * scale
            add_box(f"{name}_Tread_{t}", (0.08*scale, 0.28*scale, 0.04*scale), (tx, loc[1], tz), mat_tire, rotation=(0, angle, 0))

for i, pos in enumerate(wheel_positions):
    build_offroad_wheel(f"Wheel_{i}", pos)

# لاستیک زاپاس عقب با پایه نگهدارنده
add_box("Spare_Mount", (0.2, 0.15, 0.25), (0, -1.82, 1.02), mat_chassis)
build_offroad_wheel("Spare_Tire", (0, -1.96, 1.02), rot=(math.radians(90), 0, 0), scale=0.92)

print("مدل سه‌بعدی با تمام جزئیات فنی و پنهان با موفقیت ساخته شد!")
```

---

## ۲. ماژول پیشرفته Three.js (با پشتیبانی از فیزیک تعلیق و آج تایر)
در این کد جاوااسکریپت، بخش‌های زیربندی، سیستم تعلیق، اسنورکل، آنتن و آج تایرها نیز پیاده‌سازی شده‌اند و هر چرخ به صورت یک گروه مجزا برای چرخش و تغییر ارتفاع (Suspension Travel) آماده شده است:

```javascript
import * as THREE from 'three';

export function createDetailedOffroadCar() {
    const carRoot = new THREE.Group();

    // متریال‌ها
    const bodyMat = new THREE.MeshStandardMaterial({ color: 0xd9471e, roughness: 0.45 });
    const roofMat = new THREE.MeshStandardMaterial({ color: 0xebe6d8, roughness: 0.5 });
    const metalDark = new THREE.MeshStandardMaterial({ color: 0x1e1e22, metalness: 0.8, roughness: 0.5 });
    const chromeMat = new THREE.MeshStandardMaterial({ color: 0xcccccc, metalness: 0.9, roughness: 0.2 });
    const tireMat = new THREE.MeshStandardMaterial({ color: 0x141416, roughness: 0.85 });
    const springMat = new THREE.MeshStandardMaterial({ color: 0xcc2211, metalness: 0.5 });
    const glowMat = new THREE.MeshBasicMaterial({ color: 0xfff2cc });

    // ۱. شاسی و زیربندی پنهان (دیفرانسیل و میل‌گاردان)
    const undercarriage = new THREE.Group();
    const driveshaft = new THREE.Mesh(new THREE.CylinderGeometry(0.04, 0.04, 2.2, 8), chromeMat);
    driveshaft.rotation.x = Math.PI / 2;
    driveshaft.position.set(0, 0.48, 0);
    undercarriage.add(driveshaft);

    [-1.15, 1.15].forEach(zPos => {
        const axle = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.06, 1.8, 10), metalDark);
        axle.rotation.z = Math.PI / 2;
        axle.position.set(0, 0.45, zPos);
        const diff = new THREE.Mesh(new THREE.BoxGeometry(0.24, 0.22, 0.25), metalDark);
        diff.position.set(0, 0.45, zPos);
        undercarriage.add(axle, diff);
    });
    carRoot.add(undercarriage);

    // ۲. بدنه اصلی و تجهیزات کویری
    const bodyGroup = new THREE.Group();
    const lowerBody = new THREE.Mesh(new THREE.BoxGeometry(1.76, 0.72, 3.55), bodyMat);
    lowerBody.position.y = 0.85;
    const cabin = new THREE.Mesh(new THREE.BoxGeometry(1.62, 0.68, 2.15), bodyMat);
    cabin.position.set(0, 1.52, -0.42);
    const roof = new THREE.Mesh(new THREE.BoxGeometry(1.68, 0.08, 2.22), roofMat);
    roof.position.set(0, 1.88, -0.42);
    bodyGroup.add(lowerBody, cabin, roof);

    // اسنورکل (هواکش کنار ستون جلو)
    const snorkel = new THREE.Mesh(new THREE.CylinderGeometry(0.045, 0.045, 0.85, 10), metalDark);
    snorkel.position.set(0.88, 1.42, 0.65);
    const snorkelHead = new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.14, 0.18), metalDark);
    snorkelHead.position.set(0.88, 1.85, 0.62);
    bodyGroup.add(snorkel, snorkelHead);

    // آنتن بی‌سیم عقب
    const antenna = new THREE.Mesh(new THREE.CylinderGeometry(0.008, 0.015, 1.4, 6), chromeMat);
    antenna.position.set(-0.78, 1.65, -1.72);
    bodyGroup.add(antenna);

    // پروژکتورهای سقفی
    [-0.45, -0.15, 0.15, 0.45].forEach(xPos => {
        const spot = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.07, 0.08, 12), glowMat);
        spot.rotation.x = Math.PI / 2;
        spot.position.set(xPos, 2.02, 0.48);
        bodyGroup.add(spot);
    });

    carRoot.add(bodyGroup);

    // ۳. ساخت چرخ‌های آج‌دار به همراه کمک‌فنر
    function createWheelWithSuspension(x, y, z) {
        const unit = new THREE.Group();
        
        // کمک‌فنر
        const shock = new THREE.Mesh(new THREE.CylinderGeometry(0.04, 0.04, 0.45, 8), springMat);
        shock.position.set(x * 0.68, y + 0.2, z);
        unit.add(shock);

        // مجموعه چرخ
        const wheel = new THREE.Group();
        const tire = new THREE.Mesh(new THREE.CylinderGeometry(0.45, 0.45, 0.32, 20), tireMat);
        tire.rotation.z = Math.PI / 2;
        const rim = new THREE.Mesh(new THREE.CylinderGeometry(0.24, 0.24, 0.34, 12), chromeMat);
        rim.rotation.z = Math.PI / 2;
        wheel.add(tire, rim);

        // افزودن ۱۲ آج برجسته دور لاستیک
        for (let i = 0; i < 12; i++) {
            const angle = (Math.PI * 2 / 12) * i;
            const tread = new THREE.Mesh(new THREE.BoxGeometry(0.28, 0.04, 0.08), tireMat);
            tread.position.set(0, Math.sin(angle) * 0.45, Math.cos(angle) * 0.45);
            tread.rotation.x = -angle;
            wheel.add(tread);
        }

        wheel.position.set(x, y, z);
        unit.add(wheel);
        return { unit, wheel, shock };
    }

    const wheels = [
        createWheelWithSuspension(-0.95, 0.45, 1.15),
        createWheelWithSuspension(0.95, 0.45, 1.15),
        createWheelWithSuspension(-0.95, 0.45, -1.15),
        createWheelWithSuspension(0.95, 0.45, -1.15)
    ];

    wheels.forEach(w => carRoot.add(w.unit));

    // خروجی شامل رفرنس چرخ‌ها برای کنترل فیزیک و انیمیشن در بازی
    return {
        mesh: carRoot,
        wheels: wheels.map(w => w.wheel),
        antenna: antenna
    };
}
```

---

## ۳. ایده‌هایی برای پویاسازی این جزئیات در گیم‌پلی (Dynamic Details)
با وجود این قطعات جداگانه در مدل سه‌بعدی، می‌توانید افکت‌های زیر را در کد بازی پیاده‌سازی کنید:
1. **لرزش آنتن شلاقی (Physics Jiggle):** هنگام حرکت روی ناهمواری‌های شن، انتهای آنتن عقب با کمی تاخیر تاب بخورد.
2. **فشردگی فنرها (Suspension Compression):** هنگام فرود از تپه‌های شنی، ارتفاع `Body_Main` کمی پایین بیاید و فنرهای قرمز (`Coil_Spring`) جمع شوند.
3. **چرخش میل‌گاردان:** همزمان با گاز دادن، `Driveshaft` زیر ماشین بچرخد (که در پرش‌ها و زاویه دوربین پایین به وضوح دیده می‌شود).
4. **پاشش شن از آج تایرها:** ذرات شن (Particle System) دقیقاً از محل برخورد آج‌های عقب با زمین به هوا پرتاب شوند.