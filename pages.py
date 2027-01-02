# Pages for a check of the page helper: every kind of answer a server gives. pages.py <port>. What a page sees of the input comes back as /log
import http.server, socketserver, sys, time, urllib.parse
MAIN = '''<!doctype html><meta charset=utf-8><title>Главная</title><style>
body{margin:0;height:2000px;background:#eef;font:16px sans-serif}.a{position:absolute}
#link{left:20px;top:20px}#link:hover{background:#fc0}#text{left:20px;top:60px;width:300px;font:16px sans-serif}#list{left:20px;top:100px;width:120px}
#al{left:20px;top:140px}#co{left:120px;top:140px}#box{left:400px;top:20px;width:100px;height:100px;background:#c00;animation:m 1s linear infinite alternate}
@keyframes m{to{transform:translateX(300px)}}#clock{left:400px;top:150px}#par{left:20px;top:200px;width:500px}#in{left:600px;top:200px;width:200px;height:120px;overflow:auto;background:#fff}
</style><a id=link class=a href="/second">Ссылка на вторую</a><input id=text class=a><select id=list class=a><option>один<option>два<option>три</select>
<button id=al class=a onclick="alert('Привет')">alert</button><button id=co class=a onclick="log('confirm='+confirm('Точно?'))">confirm</button>
<div id=box class=a></div><div id=clock class=a>0</div><p id=par class=a>Абзац текста для тройного щелчка, он выделяется целиком.</p>
<div id=in class=a><div style="height:900px;background:linear-gradient(#fff,#08f)">внутри</div></div><div class=a style="top:1950px">низ страницы</div>
<script>function log(t){navigator.sendBeacon('/log',t)}var n=0;setInterval(function(){clock.textContent=++n},50);
onkeydown=function(e){log('down '+e.key+' '+e.code+(e.metaKey?' meta':'')+(e.shiftKey?' shift':''))};onkeyup=function(e){log('up '+e.key)};
text.oninput=function(){log(Math.round(performance.now())+' ms value='+text.value)};list.onchange=function(){log('list='+list.value)};ondblclick=function(){log('dblclick, selected='+getSelection())};
onclick=function(e){log('click '+e.detail+' at '+e.clientX+','+e.clientY+(e.detail==3?' selected='+getSelection():''))};oncontextmenu=function(){log('contextmenu')};
var s=0;onscroll=function(){clearTimeout(s);s=setTimeout(function(){log('scrolled to '+Math.round(scrollY))},200)};document.getElementById('in').onscroll=function(){clearTimeout(s);s=setTimeout(function(){log('box scrolled to '+Math.round(document.getElementById('in').scrollTop))},200)};
onfocus=function(){log('focus')};var mm=0;onmousemove=function(e){if(mm++<3)log('move '+e.clientX+','+e.clientY+' on '+e.target.id)};setInterval(function(){var h=link.matches(':hover');if(h!=window.hh){window.hh=h;log('link hover '+h)}},100);log('agent '+navigator.userAgent);log('languages '+navigator.languages+', visible '+document.visibilityState+', focused '+document.hasFocus()+', ratio '+devicePixelRatio+', size '+innerWidth+'x'+innerHeight);
var f=0,t0=performance.now();requestAnimationFrame(function r(){f++;performance.now()-t0<2000?requestAnimationFrame(r):log('animation frames in 2 s: '+f)});fetch('/log',{method:'POST',body:'loaded in '+Math.round(performance.now())+' ms'})</script>'''
class H(http.server.BaseHTTPRequestHandler):
    def say(self, body=b'', code=200, kind='text/html; charset=utf-8', extra=()):
        self.send_response(code); self.send_header('Content-Type', kind); self.send_header('Content-Length', str(len(body)))
        for k, v in extra: self.send_header(k, v)
        self.end_headers(); self.wfile.write(body)
    def log_message(self, f, *a): print(time.strftime('%H:%M:%S'), f % a, flush=True)
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get('Content-Length', 0))).decode('utf-8', 'replace'); p = self.path.split('?')[0]
        if p == '/log': print('   PAGE', body, flush=True); return self.say(b'', 200, 'text/plain')
        print('   POST', p, body, self.headers.get('Content-Type'), flush=True); self.say(f'<title>post</title><h1>POST: {body}</h1>'.encode())
    def do_GET(self):
        p = self.path.split('?')[0]; print('   COOKIE', p, self.headers.get('Cookie'), flush=True)
        if p == '/': self.say(MAIN.encode())
        elif p == '/second': self.say('<!doctype html><meta charset=utf-8><title>Вторая</title><h1>Вторая страница</h1><a href="browser://close">закрыть</a> <a href="steam://connect/1.2.3.4">сервер</a>'.encode())
        elif p == '/old': self.say('<title>Старая</title><body bgcolor=#ffe0c0><h1>Правила сервера: не материться</h1><p>Страница в windows-1251 без объявления.'.encode('cp1251'), 200, 'text/html')
        elif p == '/set': self.say(b'<h1>cookie set</h1>', extra=[('Set-Cookie', 'motd=ban123; Max-Age=86400; Path=/')])
        elif p == '/get': self.say(f'<h1>cookie: {self.headers.get("Cookie")}</h1>'.encode())
        elif p == '/empty': self.say()
        elif p == '/404': self.say(b'', 404)
        elif p == '/404page': self.say('<h1>Нет такой страницы</h1>'.encode(), 404)
        elif p == '/204': self.send_response(204); self.end_headers()
        elif p == '/file': self.say(b'\0' * 1000, 200, 'application/octet-stream', [('Content-Disposition', 'attachment; filename="map.zip"')])
        elif p == '/redirect': self.send_response(302); self.send_header('Location', '/second'); self.send_header('Content-Length', '0'); self.end_headers()
        elif p == '/silent': time.sleep(100)
        elif p == '/frames': self.say(b'<body style="margin:0"><iframe src="/second" width=500 height=300></iframe><iframe src="/old" width=500 height=300></iframe>')
        elif p == '/error': self.say(b'<h1>script error</h1><script>nothing.here()</script><img src=/404>')
        elif p == '/sound': self.say(b'<h1>sound</h1><script>var c=new AudioContext(),o=c.createOscillator();o.connect(c.destination);o.start();navigator.sendBeacon("/log","audio "+c.state)</script>')
        elif p == '/image.png': self.say(b'\x89PNG\r\n\x1a\n', 404, 'image/png')
        else: self.say(b'', 404)
class S(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    def server_bind(self): socketserver.TCPServer.server_bind(self); self.server_name, self.server_port = 'localhost', self.server_address[1]    # no search for the name of the machine
S(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
