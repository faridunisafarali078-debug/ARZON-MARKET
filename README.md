# АРЗОН МАРКЕТ

Бозори мобилии Android барои Тоҷикистон бо backend-и Node.js/PostgreSQL ва панелҳои истифодабаранда ва администратор.

## Таҳия

1. `backend/.env.example`-ро ба `backend/.env` нусха кунед.
2. `DATABASE_URL`, `JWT_SECRET` ва `ADMIN_PASSWORD`-и воқеӣ гузоред.
3. Серверро оғоз кунед:

```bash
cd backend
npm install
npm start
```

4. Telegram-ботро бо `TELEGRAM_BOT_TOKEN` фаъол кунед:

```bash
node bot.js
```

## Android APK

Пуш ба `main` workflow-и `.github/workflows/build-apk.yml`-ро оғоз мекунад. Он барномаи Flutter-ро месозад ва `ArzonMarket-APK`-ро ҳамчун artifact бор мекунад.

Барои сервери дилхоҳ ҳангоми сохтани APK:

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://api.example.com
```
