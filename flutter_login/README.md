# ХаанаВэ? — Django баазтай холбогдсон веб

Нэвтрэлт, бүртгэл, хэрэглэгчийн зар, хадгалсан жагсаалт, профайл, чат болон дэлгүүрийн каталог Django API / SQLite ашиглана. Нууц үгийг Django хэшилж хадгална. Хөтөчид зөвхөн нэвтрэх token хадгална; зар, чат, профайл серверээс уншигдана.

Төслийн үндсэн хавтаснаас ` .\run-dev.ps1 ` ажиллуулбал backend, веб хоёрыг хамт асаана (backend 8001, веб 5173). Chrome нээгдэнэ. `q` дарж гарахад script өөрийн эхлүүлсэн backend-ийг зогсооно. Порт завгүй бол ` .\run-dev.ps1 -BackendPort 8002 -WebPort 5174 ` ашиглаж болно.

Эсвэл тус тусад нь эхлүүлэх бол эхний PowerShell цонхонд:

```powershell
cd backend_django
.\venv\Scripts\python.exe manage.py migrate
.\venv\Scripts\python.exe manage.py runserver 127.0.0.1:8000
```

Хоёр дахь PowerShell цонхонд:

```powershell
cd flutter_login
flutter pub get
flutter run -d chrome --web-port 5173 --dart-define=MAP_API_BASE_URL=http://127.0.0.1:8000/api/
```

http://localhost:5173 дээр «Sign Up» ашиглан жинхэнэ бүртгэл үүсгэнэ. Өмнөх `user@gmail.com / 123456` demo нэвтрэлт байхгүй. Нууц үг 8-аас доошгүй тэмдэгттэй, хэт түгээмэл эсвэл дан тоо байж болохгүй.

- Бүртгүүлсний дараа имэйл, нууц үгээрээ нэвтэрнэ. Гарахад сервер token-ийг хүчингүй болгоно (ижил бүртгэлийн бусад төхөөрөмж мөн дахин нэвтэрнэ).
- «Зар нэмэх» нь серверт хадгалж бусад хэрэглэгчид харуулна. Ангиллыг Django админаас удирдана. Хадгалах хүсэлт бүтэлгүйтвэл форм цэвэрлэгдэхгүй.
- Хадгалсан жагсаалт, профайл хэрэглэгч тус бүрээр баазад хадгалагдана.
- Бусдын зар дээр «Мессеж бичих» дарж яриа нээнэ. Зарын эзэн өөрийн Мессеж хэсгээс хариулна. Нэг зарын тухай худалдан авагч бүр тусдаа яриатай. Яриаг зөвхөн хоёр оролцогч уншина. Шинэ мэдээллийг 10 секунд тутамд болон шинэчлэх товчоор татна.
- Байгууллагаар нэвтрэхэд Django staff хэрэглэгч эсвэл админы Community → Profiles хэсэгт байгууллагатай холбосон хэрэглэгч байна. Одоогийн хэрэглэгчийн дэлгэц нээгдэнэ; байгууллагын каталогийг Django админаас удирдана.
- Google/Facebook/Apple товч болон нууц үг сэргээх имэйл нь тусдаа үйлчилгээний тохиргоогүй тул ажиллахгүй хэвээр.

Backend-ийг өөр хаягт байрлуулбал `MAP_API_BASE_URL`-ийг шинэ хаягаар build хийнэ. Django талд `FRONTEND_URL`-д вебийн HTTPS origin-ийг өгнө. SQLite файлыг байнгын диск дээр хадгална; хүсвэл `DATABASE_PATH` орчны хувьсагчаар замыг тохируулна. Frontend Docker build үед `--build-arg MAP_API_BASE_URL=https://your-backend.example/api/` өгнө.

Газрын зураг OpenStreetMap ашиглана. Каталогийн тохиргоо: [MAP_API.md](../backend_django/MAP_API.md).

Шалгалт:

```powershell
# backend_django дотроос
.\venv\Scripts\python.exe manage.py test community organizations

# flutter_login дотроос
flutter test
flutter build web --dart-define=MAP_API_BASE_URL=http://127.0.0.1:8000/api/
```
