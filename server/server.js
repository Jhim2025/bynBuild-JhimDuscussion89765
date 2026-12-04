import http from 'node:http';
import { WebSocket, WebSocketServer } from 'ws';

const PORT = Number(process.env.PORT) || 3000;
const MAX_ROOM_MEMBERS = Number(process.env.MAX_ROOM_MEMBERS) || 8;
const HISTORY_LIMIT = 50;
const MAX_TEXT = 500;
const RATE_WINDOW_MS = 10_000;
const RATE_MAX = 40;

// الغرف في الذاكرة فقط: لا تُحفظ الرسائل على القرص، وتختفي عند إعادة التشغيل
const rooms = new Map(); // رمز الغرفة -> { members: Map<id, {ws, name}>, history: [] }
let nextId = 1;

const server = http.createServer((req, res) => {
  if (req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify({ ok: true, rooms: rooms.size }));
    return;
  }
  res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
  res.end('غير موجود');
});

const wss = new WebSocketServer({ server, maxPayload: 64 * 1024 });

function send(ws, data) {
  if (ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(data));
}

function broadcast(room, data, exceptId = null) {
  for (const [id, member] of room.members) {
    if (id !== exceptId) send(member.ws, data);
  }
}

// حد بسيط لعدد الرسائل لكل اتصال، لمنع الإغراق
function allowMessage(state) {
  const now = Date.now();
  state.times = state.times.filter((t) => now - t < RATE_WINDOW_MS);
  if (state.times.length >= RATE_MAX) return false;
  state.times.push(now);
  return true;
}

function join(ws, state, msg) {
  if (state.room) return send(ws, { type: 'error', message: 'أنت في غرفة بالفعل.' });

  const code = String(msg.room ?? '').trim().toUpperCase();
  const name = String(msg.name ?? '').trim();
  if (!/^[A-Z0-9]{4,12}$/.test(code)) {
    return send(ws, { type: 'error', message: 'رمز الغرفة يتكون من 4 إلى 12 حرفًا أو رقمًا إنجليزيًا.' });
  }
  if (name.length < 1 || name.length > 20) {
    return send(ws, { type: 'error', message: 'الاسم يجب أن يكون من 1 إلى 20 حرفًا.' });
  }

  let room = rooms.get(code);
  if (!room) {
    room = { members: new Map(), history: [] };
    rooms.set(code, room);
  }
  if (room.members.size >= MAX_ROOM_MEMBERS) {
    return send(ws, { type: 'error', message: 'الغرفة مكتملة.' });
  }

  state.room = code;
  state.name = name;
  const peers = [...room.members].map(([id, m]) => ({ id, name: m.name }));
  room.members.set(state.id, { ws, name });
  broadcast(room, { type: 'peer-joined', peer: { id: state.id, name } }, state.id);
  send(ws, { type: 'joined', id: state.id, room: code, peers, history: room.history });
}

function leave(state) {
  if (!state.room) return;
  const code = state.room;
  state.room = null;
  const room = rooms.get(code);
  if (!room) return;
  room.members.delete(state.id);
  broadcast(room, { type: 'peer-left', id: state.id });
  if (room.members.size === 0) rooms.delete(code);
}

function chat(ws, state, msg) {
  const room = state.room ? rooms.get(state.room) : null;
  if (!room) return send(ws, { type: 'error', message: 'ادخل إلى غرفة أولًا.' });

  const text = String(msg.text ?? '').trim();
  if (text.length < 1 || text.length > MAX_TEXT) {
    return send(ws, { type: 'error', message: `الرسالة يجب أن تكون من 1 إلى ${MAX_TEXT} حرف.` });
  }

  const entry = { from: { id: state.id, name: state.name }, text, at: Date.now() };
  room.history.push(entry);
  if (room.history.length > HISTORY_LIMIT) room.history.shift();
  broadcast(room, { type: 'chat', ...entry });
}

// ينقل رسائل الإشارة (SDP وICE) بين طرفين في الغرفة نفسها فقط
function signal(ws, state, msg) {
  const room = state.room ? rooms.get(state.room) : null;
  if (!room) return send(ws, { type: 'error', message: 'ادخل إلى غرفة أولًا.' });

  const target = room.members.get(String(msg.to ?? ''));
  if (!target) return send(ws, { type: 'error', message: 'الطرف غير متصل حاليًا.' });
  if (!msg.data || typeof msg.data !== 'object') {
    return send(ws, { type: 'error', message: 'بيانات الإشارة غير صالحة.' });
  }
  send(target.ws, { type: 'signal', from: state.id, data: msg.data });
}

wss.on('connection', (ws) => {
  const state = { id: String(nextId++), room: null, name: '', times: [] };

  ws.on('message', (raw) => {
    if (!allowMessage(state)) {
      return send(ws, { type: 'error', message: 'أرسلت رسائل كثيرة في وقت قصير. انتظر قليلًا.' });
    }
    let msg;
    try {
      msg = JSON.parse(raw.toString());
    } catch {
      return send(ws, { type: 'error', message: 'رسالة غير صالحة.' });
    }
    if (!msg || typeof msg !== 'object') {
      return send(ws, { type: 'error', message: 'رسالة غير صالحة.' });
    }
    switch (msg.type) {
      case 'join':
        return join(ws, state, msg);
      case 'chat':
        return chat(ws, state, msg);
      case 'signal':
        return signal(ws, state, msg);
      default:
        return send(ws, { type: 'error', message: 'نوع رسالة غير معروف.' });
    }
  });

  ws.on('close', () => leave(state));
  ws.on('error', () => leave(state));
});

server.listen(PORT, () => {
  console.log(`خادم JhimDuscussion يعمل على المنفذ ${PORT}`);
});

const shutdown = () => {
  wss.close();
  server.close(() => process.exit(0));
};
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
