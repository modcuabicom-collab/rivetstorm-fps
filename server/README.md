# Rivetstorm 4v4 WebSocket Server (Render.com Ready)

## GitHub & Render Kurulumu
1. Bu projeyi (`fps2`) GitHub'a pushlayın.
2. [Render.com](https://render.com) üzerinde **New + -> Web Service** veya **Blueprint (`render.yaml`)** seçin ve GitHub reponuzu bağlayın.
3. Blueprint kullanmıyorsanız ayarlar:
   - **Root Directory**: `server`
   - **Build Command**: `npm install`
   - **Start Command**: `npm start`
4. Render size `https://uygulama-adiniz.onrender.com` adresini verecektir.
5. Godot oyununda **Online 4v4** menüsüne `wss://uygulama-adiniz.onrender.com` yazıp bağlanın! (Yerel test için: `ws://localhost:8080`)
