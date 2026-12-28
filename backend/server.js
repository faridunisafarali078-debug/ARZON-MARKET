require('dotenv').config();

const express = require('express');
const cors = require('cors');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const multer = require('multer');
const path = require('path');
const fs = require('fs');
const { Pool } = require('pg');

if (!process.env.DATABASE_URL || !process.env.JWT_SECRET) {
  console.error('ХАТОГӢ: DATABASE_URL ё JWT_SECRET дар .env танзим нашудааст!');
  process.exit(1);
}
if (/^(PUT_|CHANGE_|example|test)/i.test(process.env.JWT_SECRET)) {
  console.error('ХАТОГӢ: JWT_SECRET-и бехатар истифода баред!');
  process.exit(1);
}

const app = express();
app.use(cors());
app.use(express.json({ limit: '2mb' }));

const uploadDir = path.join(__dirname, 'uploads');
fs.mkdirSync(uploadDir, { recursive: true });
app.use('/uploads', express.static(uploadDir));

const storage = multer.diskStorage({
  destination: (_, __, cb) => cb(null, uploadDir),
  filename: (_, file, cb) => {
    const ext = path.extname(file.originalname || '.jpg').toLowerCase();
    cb(null, `${Date.now()}-${Math.round(Math.random() * 1e6)}${ext}`);
  }
});
const upload = multer({
  storage,
  limits: { fileSize: 25 * 1024 * 1024 },
  fileFilter: (_, file, cb) => cb(null, /^image\/(jpeg|png|webp)$/.test(file.mimetype))
});

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: process.env.DATABASE_URL.includes('localhost') || process.env.DATABASE_URL.includes('127.0.0.1')
    ? false : { rejectUnauthorized: false }
});

const AD_PRICE = Number(process.env.AD_PRICE_TJS || 25);
const PAYMENT_PHONE = process.env.PAYMENT_PHONE || '+992711480202';

async function initDb() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS users (
      id SERIAL PRIMARY KEY, full_name VARCHAR(120) NOT NULL,
      phone VARCHAR(20) UNIQUE NOT NULL, password_hash TEXT NOT NULL,
      city VARCHAR(80) DEFAULT 'Душанбе', is_blocked BOOLEAN DEFAULT FALSE,
      role VARCHAR(20) DEFAULT 'user', created_at TIMESTAMP DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS categories (
      id SERIAL PRIMARY KEY, slug VARCHAR(60) UNIQUE NOT NULL,
      name_tg VARCHAR(120) NOT NULL, name_ru VARCHAR(120) NOT NULL,
      icon_name VARCHAR(50) DEFAULT 'category'
    );
    CREATE TABLE IF NOT EXISTS ads (
      id SERIAL PRIMARY KEY, user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
      category_id INTEGER REFERENCES categories(id),
      title VARCHAR(200) NOT NULL, description TEXT NOT NULL,
      price NUMERIC(12,2) NOT NULL DEFAULT 0, city VARCHAR(80) NOT NULL,
      phone VARCHAR(20) NOT NULL, images JSONB DEFAULT '[]',
      status VARCHAR(25) DEFAULT 'pending_payment', created_at TIMESTAMP DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS payments (
      id SERIAL PRIMARY KEY, user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
      ad_id INTEGER UNIQUE REFERENCES ads(id) ON DELETE CASCADE,
      amount NUMERIC(10,2) NOT NULL DEFAULT 25.00,
      bank_name VARCHAR(60) NOT NULL, target_phone VARCHAR(20) NOT NULL,
      receipt_url TEXT, status VARCHAR(20) DEFAULT 'pending',
      verified_by INTEGER REFERENCES users(id),
      created_at TIMESTAMP DEFAULT NOW(), verified_at TIMESTAMP
    );
    CREATE TABLE IF NOT EXISTS favorites (
      user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
      ad_id INTEGER REFERENCES ads(id) ON DELETE CASCADE,
      PRIMARY KEY (user_id, ad_id)
    );
    CREATE TABLE IF NOT EXISTS messages (
      id SERIAL PRIMARY KEY, ad_id INTEGER REFERENCES ads(id) ON DELETE CASCADE,
      sender_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
      receiver_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
      text TEXT NOT NULL, created_at TIMESTAMP DEFAULT NOW()
    );
  `);

  await pool.query(`
    INSERT INTO categories (slug,name_tg,name_ru,icon_name) VALUES
    ('cars','Мошин ва нақлиёт','Авто и транспорт','directions_car'),
    ('realestate','Хона ва амвол','Недвижимость','home_work'),
    ('phones','Телефон ва планшет','Телефоны и планшеты','smartphone'),
    ('computers','Компютер ва техника','Компьютеры и техника','computer'),
    ('clothing','Либос','Одежда','checkroom'),
    ('shoes','Пойафзол','Обувь','ice_skating'),
    ('furniture','Мебел','Мебель','chair'),
    ('appliances','Асбобҳои рӯзгор','Бытовая техника','kitchen'),
    ('jobs','Кор ва ҷустуҷӯи кор','Работа и вакансии','work'),
    ('services','Хизматрасонӣ','Услуги','build'),
    ('animals','Ҳайвонот','Животные','pets'),
    ('kids','Молҳои кӯдакона','Детские товары','child_friendly'),
    ('sports','Варзиш','Спорт','sports_soccer'),
    ('beauty','Зебоӣ ва саломатӣ','Красота и здоровье','spa'),
    ('chinese','Молҳои чинӣ','Китайские товары','local_shipping'),
    ('other','Дигар молҳо','Другие товары','category')
    ON CONFLICT (slug) DO NOTHING
  `);

  const adminPhone = process.env.ADMIN_PHONE;
  const adminPass = process.env.ADMIN_PASSWORD;
  if (adminPhone && adminPass && !/^PUT_/i.test(adminPass)) {
    const existing = await pool.query('SELECT id FROM users WHERE phone=$1', [adminPhone]);
    if (!existing.rows[0]) {
      const hash = await bcrypt.hash(adminPass, 12);
      await pool.query(
        `INSERT INTO users(full_name,phone,password_hash,city,role) VALUES($1,$2,$3,$4,'admin')`,
        ['Администратор', adminPhone, hash, 'Душанбе']
      );
    }
  }
}

const auth = async (req, res, next) => {
  const token = req.headers.authorization?.split(' ')[1];
  if (!token) return res.status(401).json({ error: 'Токен нест' });
  try {
    const decoded = jwt.verify(token, process.env.JWT_SECRET);
    const { rows } = await pool.query(
      'SELECT id,full_name,phone,city,role,is_blocked FROM users WHERE id=$1',
      [decoded.id]
    );
    if (!rows[0]) return res.status(401).json({ error: 'Корбар ёфт нашуд' });
    if (rows[0].is_blocked) return res.status(403).json({ error: 'Ҳисоб маҳдуд шудааст' });
    req.user = rows[0];
    next();
  } catch {
    res.status(401).json({ error: 'Токени нодуруст' });
  }
};
const adminOnly = (req, res, next) =>
  req.user.role === 'admin' ? next() : res.status(403).json({ error: 'Танҳо барои администратор' });

app.get('/api/health', (_, res) => res.json({ ok: true, service: 'ARZON MARKET' }));

app.post('/api/auth/register', async (req, res) => {
  try {
    const { full_name, phone, password, city } = req.body;
    if (!full_name?.trim() || !phone?.trim() || !password || password.length < 8)
      return res.status(400).json({ error: 'Парол ҳадди ақал 8 аломат бошад ва ҳамаи майдонҳо пур шаванд' });
    const hash = await bcrypt.hash(password, 12);
    const { rows } = await pool.query(
      `INSERT INTO users(full_name,phone,password_hash,city)
       VALUES($1,$2,$3,$4) RETURNING id,full_name,phone,city,role,is_blocked`,
      [full_name.trim(), phone.trim(), hash, (city || 'Душанбе').trim()]
    );
    const token = jwt.sign({ id: rows[0].id }, process.env.JWT_SECRET, { expiresIn: '30d' });
    res.json({ user: rows[0], token });
  } catch (err) {
    if (err.code === '23505') return res.status(400).json({ error: 'Ин рақам аллакай сабт шудааст' });
    res.status(500).json({ error: 'Хатогии сервер' });
  }
});

app.post('/api/auth/login', async (req, res) => {
  try {
    const { phone, password } = req.body;
    const { rows } = await pool.query('SELECT * FROM users WHERE phone=$1', [phone?.trim()]);
    if (!rows[0] || !(await bcrypt.compare(password || '', rows[0].password_hash)))
      return res.status(400).json({ error: 'Рақам ё парол нодуруст' });
    if (rows[0].is_blocked) return res.status(403).json({ error: 'Ҳисоб маҳдуд шудааст' });
    const token = jwt.sign({ id: rows[0].id }, process.env.JWT_SECRET, { expiresIn: '30d' });
    const { password_hash, ...safeUser } = rows[0];
    res.json({ user: safeUser, token });
  } catch {
    res.status(500).json({ error: 'Хатогии сервер' });
  }
});

app.get('/api/categories', async (_, res) => {
  const { rows } = await pool.query('SELECT * FROM categories ORDER BY id');
  res.json(rows);
});

app.get('/api/ads', async (req, res) => {
  try {
    const { q, category_id, city, sort } = req.query;
    let query = `
      SELECT a.*, c.name_tg category_tg,c.name_ru category_ru,u.full_name seller_name
      FROM ads a JOIN categories c ON c.id=a.category_id JOIN users u ON u.id=a.user_id
      WHERE a.status='active' AND u.is_blocked=FALSE`;
    const params = [];
    if (q) { params.push(`%${q}%`); query += ` AND (a.title ILIKE $${params.length} OR a.description ILIKE $${params.length})`; }
    if (category_id) { params.push(Number(category_id)); query += ` AND a.category_id=$${params.length}`; }
    if (city) { params.push(`%${city}%`); query += ` AND a.city ILIKE $${params.length}`; }
    if (sort === 'cheapest') query += ' ORDER BY a.price ASC';
    else if (sort === 'expensive') query += ' ORDER BY a.price DESC';
    else query += ' ORDER BY a.created_at DESC';
    const { rows } = await pool.query(query, params);
    res.json(rows);
  } catch {
    res.status(500).json({ error: 'Хатогии сервер' });
  }
});

app.get('/api/my-ads', auth, async (req, res) => {
  const { rows } = await pool.query('SELECT * FROM ads WHERE user_id=$1 ORDER BY created_at DESC', [req.user.id]);
  res.json(rows);
});

app.post('/api/ads', auth, upload.array('images', 6), async (req, res) => {
  try {
    const { category_id, title, description, price, city, phone } = req.body;
    if (!title?.trim() || !phone?.trim() || !Number.isFinite(Number(price)))
      return res.status(400).json({ error: 'Ном, нарх ва телефонро пур кунед' });
    const images = (req.files || []).map(f => `/uploads/${f.filename}`);
    const { rows } = await pool.query(
      `INSERT INTO ads(user_id,category_id,title,description,price,city,phone,images,status)
       VALUES($1,$2,$3,$4,$5,$6,$7,$8,'pending_payment') RETURNING *`,
      [req.user.id, Number(category_id || 16), title.trim(), (description || '').trim(),
       Number(price), (city || 'Душанбе').trim(), phone.trim(), JSON.stringify(images)]
    );
    res.json({ ad: rows[0], payment_info: { amount: AD_PRICE, phone: PAYMENT_PHONE } });
  } catch {
    res.status(500).json({ error: 'Хатогии сервер' });
  }
});

app.put('/api/ads/:id', auth, async (req, res) => {
  const { title, description, price, city, phone } = req.body;
  const { rows } = await pool.query(
    `UPDATE ads SET title=COALESCE($1,title),description=COALESCE($2,description),
     price=COALESCE($3,price),city=COALESCE($4,city),phone=COALESCE($5,phone)
     WHERE id=$6 AND (user_id=$7 OR $8='admin') RETURNING *`,
    [title, description, price, city, phone, req.params.id, req.user.id, req.user.role]
  );
  if (!rows[0]) return res.status(404).json({ error: 'Эълон ёфт нашуд ё иҷозат нест' });
  res.json(rows[0]);
});

app.delete('/api/ads/:id', auth, async (req, res) => {
  const { rowCount } = await pool.query(
    'DELETE FROM ads WHERE id=$1 AND (user_id=$2 OR $3=$4)',
    [req.params.id, req.user.id, req.user.role, 'admin']
  );
  if (!rowCount) return res.status(404).json({ error: 'Эълон ёфт нашуд ё иҷозат нест' });
  res.json({ success: true });
});

app.post('/api/payments', auth, upload.single('receipt'), async (req, res) => {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { ad_id, bank_name } = req.body;
    const ad = await client.query('SELECT id FROM ads WHERE id=$1 AND user_id=$2', [ad_id, req.user.id]);
    if (!ad.rows[0]) throw new Error('Эълон ёфт нашуд');
    if ((await client.query('SELECT id FROM payments WHERE ad_id=$1', [ad_id])).rows[0])
      throw new Error('Барои ин эълон пардохт аллакай фиристода шудааст');
    const receiptUrl = req.file ? `/uploads/${req.file.filename}` : null;
    const { rows } = await client.query(
      `INSERT INTO payments(user_id,ad_id,amount,bank_name,target_phone,receipt_url,status)
       VALUES($1,$2,$3,$4,$5,$6,'pending') RETURNING *`,
      [req.user.id, ad_id, AD_PRICE, bank_name || 'Душанбе Сити', PAYMENT_PHONE, receiptUrl]
    );
    await client.query(`UPDATE ads SET status='pending_review' WHERE id=$1`, [ad_id]);
    await client.query('COMMIT');
    res.json(rows[0]);
  } catch (err) {
    await client.query('ROLLBACK');
    res.status(400).json({ error: err.message });
  } finally {
    client.release();
  }
});

app.get('/api/payments/my', auth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT p.*,a.title ad_title FROM payments p LEFT JOIN ads a ON a.id=p.ad_id
     WHERE p.user_id=$1 ORDER BY p.created_at DESC`,
    [req.user.id]
  );
  res.json(rows);
});

app.post('/api/favorites/:ad_id', auth, async (req, res) => {
  const exists = await pool.query('SELECT 1 FROM favorites WHERE user_id=$1 AND ad_id=$2', [req.user.id, req.params.ad_id]);
  if (exists.rows[0]) {
    await pool.query('DELETE FROM favorites WHERE user_id=$1 AND ad_id=$2', [req.user.id, req.params.ad_id]);
    return res.json({ favorited: false });
  }
  await pool.query('INSERT INTO favorites(user_id,ad_id) VALUES($1,$2)', [req.user.id, req.params.ad_id]);
  res.json({ favorited: true });
});

app.get('/api/favorites', auth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT a.*,u.full_name seller_name FROM favorites f JOIN ads a ON a.id=f.ad_id
     JOIN users u ON u.id=a.user_id WHERE f.user_id=$1 ORDER BY a.created_at DESC`,
    [req.user.id]
  );
  res.json(rows);
});

app.post('/api/messages', auth, async (req, res) => {
  const { ad_id, receiver_id, text } = req.body;
  if (!text?.trim()) return res.status(400).json({ error: 'Матн холӣ аст' });
  const { rows } = await pool.query(
    'INSERT INTO messages(ad_id,sender_id,receiver_id,text) VALUES($1,$2,$3,$4) RETURNING *',
    [ad_id, req.user.id, receiver_id, text.trim()]
  );
  res.json(rows[0]);
});

app.get('/api/messages', auth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT m.*,s.full_name sender_name,r.full_name receiver_name,a.title ad_title
     FROM messages m JOIN users s ON s.id=m.sender_id JOIN users r ON r.id=m.receiver_id
     LEFT JOIN ads a ON a.id=m.ad_id
     WHERE m.sender_id=$1 OR m.receiver_id=$1 ORDER BY m.created_at DESC`,
    [req.user.id]
  );
  res.json(rows);
});

app.get('/api/admin/stats', auth, adminOnly, async (_, res) => {
  const users = await pool.query('SELECT COUNT(*) FROM users');
  const active = await pool.query("SELECT COUNT(*) FROM ads WHERE status='active'");
  const pending = await pool.query("SELECT COUNT(*) FROM payments WHERE status='pending'");
  const revenue = await pool.query(`
    SELECT COALESCE(SUM(CASE WHEN verified_at>=NOW()-INTERVAL '1 day' THEN amount ELSE 0 END),0) daily_tjs,
           COALESCE(SUM(CASE WHEN verified_at>=NOW()-INTERVAL '7 days' THEN amount ELSE 0 END),0) weekly_tjs,
           COALESCE(SUM(CASE WHEN verified_at>=NOW()-INTERVAL '30 days' THEN amount ELSE 0 END),0) monthly_tjs,
           COALESCE(SUM(amount),0) total_tjs
    FROM payments WHERE status='approved'
  `);
  res.json({
    users: Number(users.rows[0].count),
    active_ads: Number(active.rows[0].count),
    pending_payments: Number(pending.rows[0].count),
    revenue: revenue.rows[0]
  });
});

app.get('/api/admin/payments', auth, adminOnly, async (_, res) => {
  const { rows } = await pool.query(`
    SELECT p.*,u.full_name,u.phone,a.title ad_title,a.price ad_price
    FROM payments p JOIN users u ON u.id=p.user_id LEFT JOIN ads a ON a.id=p.ad_id
    ORDER BY CASE WHEN p.status='pending' THEN 0 ELSE 1 END,p.created_at DESC`);
  res.json(rows);
});

app.post('/api/admin/payments/:id/verify', auth, adminOnly, async (req, res) => {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { rows } = await client.query('SELECT * FROM payments WHERE id=$1 FOR UPDATE', [req.params.id]);
    const payment = rows[0];
    if (!payment || payment.status !== 'pending') throw new Error('Пардохт аллакай баррасӣ шудааст');
    const approve = req.body.approve === true;
    await client.query(
      'UPDATE payments SET status=$1,verified_by=$2,verified_at=NOW() WHERE id=$3',
      [approve ? 'approved' : 'rejected', req.user.id, payment.id]
    );
    await client.query('UPDATE ads SET status=$1 WHERE id=$2', [approve ? 'active' : 'rejected', payment.ad_id]);
    await client.query('COMMIT');
    res.json({ success: true });
  } catch (err) {
    await client.query('ROLLBACK');
    res.status(400).json({ error: err.message });
  } finally {
    client.release();
  }
});

app.get('/api/admin/users', auth, adminOnly, async (_, res) => {
  const { rows } = await pool.query(
    'SELECT id,full_name,phone,city,role,is_blocked,created_at FROM users ORDER BY created_at DESC'
  );
  res.json(rows);
});

app.patch('/api/admin/users/:id/block', auth, adminOnly, async (req, res) => {
  await pool.query('UPDATE users SET is_blocked=$1 WHERE id=$2', [Boolean(req.body.is_blocked), req.params.id]);
  res.json({ success: true });
});

app.get('/api/admin/ads', auth, adminOnly, async (_, res) => {
  const { rows } = await pool.query(
    'SELECT a.*,u.full_name seller_name FROM ads a JOIN users u ON u.id=a.user_id ORDER BY a.created_at DESC'
  );
  res.json(rows);
});

app.patch('/api/admin/ads/:id/status', auth, adminOnly, async (req, res) => {
  await pool.query('UPDATE ads SET status=$1 WHERE id=$2', [req.body.status, req.params.id]);
  res.json({ success: true });
});

const PORT = process.env.PORT || 5000;
initDb()
  .then(() => app.listen(PORT, () => console.log(`ARZON MARKET Server on port ${PORT}`)))
  .catch(err => { console.error('DB Error:', err.message); process.exit(1); });
