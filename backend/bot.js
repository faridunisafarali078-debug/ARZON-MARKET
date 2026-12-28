require('dotenv').config();

const token = process.env.TELEGRAM_BOT_TOKEN;
if (!token) {
  console.error('TELEGRAM_BOT_TOKEN танзим нашудааст');
  process.exit(1);
}

const api = `https://api.telegram.org/bot${token}`;
let offset = 0;

async function telegram(method, body) {
  const response = await fetch(`${api}/${method}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  if (!response.ok) throw new Error(`Telegram API: ${response.status}`);
  return response.json();
}

async function poll() {
  try {
    const response = await fetch(`${api}/getUpdates?timeout=30&offset=${offset}`);
    if (!response.ok) throw new Error(`Telegram API: ${response.status}`);
    const result = await response.json();
    for (const update of result.result || []) {
      offset = update.update_id + 1;
      const message = update.message;
      if (!message?.text) continue;
      const chatId = message.chat.id;
      const text = message.text;
      let reply;

      if (text === '/start') {
        reply =
          'Хуш омадед ба АРЗОН МАРКЕТ!\n\n' +
          '/categories - категорияҳо\n' +
          '/new - дастури ҷойгир кардани эълон\n' +
          '/help - дастур';
      } else if (text === '/categories') {
        reply =
          'Категорияҳо:\nМошин ва нақлиёт, Хона ва амвол, Телефон ва планшет, ' +
          'Компютер, Либос, Пойафзол, Мебел, Асбобҳои рӯзгор, Кор, Хизматрасонӣ, ' +
          'Ҳайвонот, Кӯдакон, Варзиш, Зебоӣ, Молҳои чинӣ, Дигар';
      } else if (text === '/new') {
        reply =
          'Эълонро аз барномаи Android ворид кунед. Ҷойгиркунӣ 25 сомонӣ мебошад.\n' +
          'Расидро ба администратор фиристонед: +992711480202';
      } else {
        reply = 'Барои фармоиши дастрас /help-ро истифода баред.';
      }

      await telegram('sendMessage', { chat_id: chatId, text: reply });
    }
  } catch (error) {
    console.error(error.message);
  }
  setTimeout(poll, 1000);
}

console.log('ARZON MARKET Telegram bot started');
poll();
