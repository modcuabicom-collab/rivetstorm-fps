const http = require('http');
const { WebSocketServer } = require('ws');

const PORT = process.env.PORT || 8080;
const MAX_PER_TEAM = 4;
const MAX_PLAYERS = MAX_PER_TEAM * 2; // 4v4 = 8

// 5 permanent ready-to-join 4v4 server rooms + custom room support
const rooms = new Map();

function createRoom(id, name, permanent = false) {
  const room = {
    id,
    name,
    permanent,
    players: new Map(), // clientId -> playerState
    scores: { red: 0, blue: 0 },
  };
  rooms.set(id, room);
  return room;
}

createRoom('room-1', '1. Foundry Alpha (4v4)', true);
createRoom('room-2', '2. Furnace Beta (4v4)', true);
createRoom('room-3', '3. Gantry Gamma (4v4)', true);
createRoom('room-4', '4. Reactor Delta (4v4)', true);
createRoom('room-5', '5. Yard Omega (4v4)', true);

let nextClientId = 1;
let nextCustomId = 6;

const server = http.createServer((req, res) => {
  if (req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, rooms: rooms.size }));
    return;
  }
  res.writeHead(200, { 'Content-Type': 'text/plain' });
  res.end('Rivetstorm 4v4 WebSocket Server is running.');
});

const wss = new WebSocketServer({ server });

function send(ws, obj) {
  if (ws.readyState === 1) {
    ws.send(JSON.stringify(obj));
  }
}

function broadcastRoom(room, obj, exceptId = null) {
  const raw = JSON.stringify(obj);
  for (const [cid, p] of room.players) {
    if (cid !== exceptId && p.ws.readyState === 1) {
      p.ws.send(raw);
    }
  }
}

function getRoomList() {
  const list = [];
  for (const r of rooms.values()) {
    let red = 0;
    let blue = 0;
    for (const p of r.players.values()) {
      if (p.team === 0) red++;
      else blue++;
    }
    list.push({
      id: r.id,
      name: r.name,
      players: r.players.size,
      max: MAX_PLAYERS,
      red,
      blue,
      permanent: r.permanent,
    });
  }
  return list;
}

function broadcastLobby() {
  const payload = JSON.stringify({ t: 'rooms', list: getRoomList() });
  for (const client of wss.clients) {
    if (client.readyState === 1 && !client._roomId) {
      client.send(payload);
    }
  }
}

function leaveCurrentRoom(ws) {
  const roomId = ws._roomId;
  if (!roomId) return;
  const room = rooms.get(roomId);
  ws._roomId = null;
  if (!room) return;
  room.players.delete(ws._cid);
  broadcastRoom(room, { t: 'left', id: ws._cid });
  if (!room.permanent && room.players.size === 0) {
    rooms.delete(roomId);
  }
  broadcastLobby();
}

wss.on('connection', (ws) => {
  const cid = String(nextClientId++);
  ws._cid = cid;
  ws._roomId = null;

  send(ws, { t: 'welcome', id: cid, rooms: getRoomList() });

  ws.on('message', (buf) => {
    let msg;
    try {
      msg = JSON.parse(buf.toString());
    } catch {
      return;
    }

    switch (msg.t) {
      case 'list': {
        send(ws, { t: 'rooms', list: getRoomList() });
        break;
      }

      case 'create': {
        const name = String(msg.name || `Custom Room #${nextCustomId}`).slice(0, 32);
        const rid = `custom-${nextCustomId++}`;
        createRoom(rid, `${name} (4v4)`, false);
        joinRoom(ws, rid, msg.nick);
        broadcastLobby();
        break;
      }

      case 'join': {
        joinRoom(ws, String(msg.room || 'room-1'), msg.nick);
        break;
      }

      case 'quickjoin': {
        let best = null;
        for (const r of rooms.values()) {
          if (r.players.size > 0 && r.players.size < MAX_PLAYERS) {
            if (!best || r.players.size > best.players.size) best = r;
          }
        }
        if (!best) {
          for (const r of rooms.values()) {
            if (r.players.size < MAX_PLAYERS) { best = r; break; }
          }
        }
        if (best) joinRoom(ws, best.id, msg.nick);
        else send(ws, { t: 'err', msg: 'All rooms are full (4v4).' });
        break;
      }

      case 'leave': {
        leaveCurrentRoom(ws);
        send(ws, { t: 'rooms', list: getRoomList() });
        break;
      }

      case 'state': {
        const room = rooms.get(ws._roomId);
        if (!room) return;
        const p = room.players.get(cid);
        if (!p) return;
        p.x = Number(msg.x) || 0;
        p.y = Number(msg.y) || 0;
        p.z = Number(msg.z) || 0;
        p.yaw = Number(msg.yaw) || 0;
        p.hp = Number(msg.hp) || 0;
        broadcastRoom(room, {
          t: 'state',
          id: cid,
          x: p.x,
          y: p.y,
          z: p.z,
          yaw: p.yaw,
          hp: p.hp,
        }, cid);
        break;
      }

      case 'shoot': {
        const room = rooms.get(ws._roomId);
        if (!room) return;
        broadcastRoom(room, {
          t: 'shoot',
          id: cid,
          fx: msg.fx, fy: msg.fy, fz: msg.fz,
          tx: msg.tx, ty: msg.ty, tz: msg.tz,
        }, cid);
        break;
      }

      case 'hit': {
        const room = rooms.get(ws._roomId);
        if (!room) return;
        const target = room.players.get(String(msg.target));
        const attacker = room.players.get(cid);
        if (!target || !attacker || target.team === attacker.team) return;
        const dmg = Math.min(80, Math.max(1, Number(msg.dmg) || 17));
        send(target.ws, { t: 'dmg', from: cid, dmg, x: attacker.x, z: attacker.z });
        break;
      }

      case 'kill': {
        const room = rooms.get(ws._roomId);
        if (!room) return;
        const killer = room.players.get(String(msg.killer));
        const victim = room.players.get(cid);
        if (killer) {
          if (killer.team === 0) room.scores.red++;
          else room.scores.blue++;
        }
        broadcastRoom(room, {
          t: 'score',
          red: room.scores.red,
          blue: room.scores.blue,
          killer: msg.killer,
          victim: cid,
          killerNick: killer ? killer.nick : 'Unknown',
          victimNick: victim ? victim.nick : 'Unknown',
        });
        break;
      }

      case 'team': {
        const room = rooms.get(ws._roomId);
        if (!room) return;
        const p = room.players.get(cid);
        if (!p) return;
        const target = (msg.team === 0 || msg.team === 1) ? msg.team : (p.team === 0 ? 1 : 0);
        let cnt = 0;
        for (const op of room.players.values()) {
          if (op.team === target) cnt++;
        }
        if (cnt >= MAX_PER_TEAM) {
          send(ws, { t: 'err', msg: 'Seçilen takım dolu (4/4).' });
          return;
        }
        p.team = target;
        broadcastRoom(room, { t: 'team', id: cid, team: target });
        broadcastLobby();
        break;
      }
    }
  });

  ws.on('close', () => {
    leaveCurrentRoom(ws);
  });
});

function joinRoom(ws, roomId, nickRaw) {
  leaveCurrentRoom(ws);
  const room = rooms.get(roomId);
  if (!room) {
    send(ws, { t: 'err', msg: 'Room not found.' });
    return;
  }
  if (room.players.size >= MAX_PLAYERS) {
    send(ws, { t: 'err', msg: 'Room is full (4v4).' });
    return;
  }

  let red = 0;
  let blue = 0;
  for (const p of room.players.values()) {
    if (p.team === 0) red++;
    else blue++;
  }
  const team = red <= blue ? 0 : 1;
  const nick = String(nickRaw || `Player_${ws._cid}`).slice(0, 16);

  const player = {
    ws,
    id: ws._cid,
    nick,
    team,
    x: 0,
    y: 0,
    z: team === 0 ? 28 : -28,
    yaw: team === 0 ? 0 : Math.PI,
    hp: 100,
  };
  room.players.set(ws._cid, player);
  ws._roomId = roomId;

  const others = [];
  for (const [oid, op] of room.players) {
    if (oid !== ws._cid) {
      others.push({
        id: op.id,
        nick: op.nick,
        team: op.team,
        x: op.x,
        y: op.y,
        z: op.z,
        yaw: op.yaw,
        hp: op.hp,
      });
    }
  }

  send(ws, {
    t: 'joined',
    room: roomId,
    roomName: room.name,
    team,
    myId: ws._cid,
    scores: room.scores,
    others,
  });

  broadcastRoom(room, {
    t: 'join',
    id: ws._cid,
    nick,
    team,
    x: player.x,
    y: player.y,
    z: player.z,
    yaw: player.yaw,
    hp: 100,
  }, ws._cid);

  broadcastLobby();
}

server.listen(PORT, () => {
  console.log(`Rivetstorm 4v4 Server listening on port ${PORT}`);
});
