# Pages of ban systems for a check of the page helper: cookies.py <port>. Every request is printed with the cookies it brought, a page tells its own view as /log
import http.server, re, socket, socketserver, sys, threading, time, urllib.parse
YEAR = 365 * 86400
VARIANTS = (('legacy', YEAR, '', 0, 0), ('lax', YEAR, 'Lax', 0, 0), ('strict', YEAR, 'Strict', 0, 0), ('none_insecure', YEAR, 'None', 0, 0), ('none_secure', YEAR, 'None', 1, 0),
    ('session', 0, '', 0, 0), ('decade', 10 * YEAR, '', 0, 0), ('httponly', YEAR, '', 0, 1))
def cookie(name, value, age, site='', secure=0, http=0):
    c = f'{name}={value}; Path=/'
    if age: c += '; Expires=' + time.strftime('%a, %d %b %Y %H:%M:%S GMT', time.gmtime(time.time() + age)) + f'; Max-Age={age}'
    return ('Set-Cookie', c + (f'; SameSite={site}' if site else '') + ('; Secure' if secure else '') + ('; HttpOnly' if http else ''))
SEES = '''<script>function names(){return document.cookie.split('; ').map(function(c){return c.split('=')[0]}).sort().join(' ')}
function log(t){navigator.sendBeacon('/log',t)}function sees(w){var s='?';try{s=localStorage.ban}catch(e){s=e.name}log(w+': document.cookie ['+names()+'], localStorage '+s)}</script>'''
JS = '''<canvas id=cv></canvas><script>var r=[];function row(n,f){var v;try{v=f()}catch(e){v='no '+e.name}r.push(n+'='+(v===true?'yes':v===false?'no':v))}
function syn(n,c){row(n,function(){new Function(c);return true})}
syn('es2015','let a=1;const b=()=>a;class C{}');syn('es2017','async function f(){await 1}');syn('es2020','var o={};return o?.a??1');
row('promise',function(){return typeof Promise=='function'});row('fetch',function(){return typeof fetch=='function'});row('intl',function(){return new Intl.NumberFormat().format(1234567.89)});
row('localStorage',function(){localStorage.t='1';return localStorage.t=='1'});row('indexedDB',function(){return !!window.indexedDB});row('webSocket',function(){return typeof WebSocket=='function'});
row('grid',function(){return CSS.supports('display','grid')});row('canvas',function(){return !!cv.getContext('2d')});row('webgl',function(){return !!document.createElement('canvas').getContext('webgl')});
row('wasm',function(){return !!new WebAssembly.Module(new Uint8Array([0,97,115,109,1,0,0,0]))});row('cookieEnabled',function(){return navigator.cookieEnabled});
row('mp4',function(){return !!document.createElement('video').canPlayType('video/mp4; codecs="avc1.42E01E"')});row('mp3',function(){return !!document.createElement('audio').canPlayType('audio/mpeg')});
var q=indexedDB.open('ban',1);q.onupgradeneeded=function(){q.result.createObjectStore('s')};q.onsuccess=function(){log('indexedDB opened')};q.onerror=function(){log('indexedDB '+q.error)};log(r.join(', '))</script>'''
class H(http.server.BaseHTTPRequestHandler):
    def page(self, body, extra=(), code=200):
        body = ('<!doctype html><meta charset=utf-8>' + SEES + body).encode(); self.send_response(code); self.send_header('Content-Type', 'text/html; charset=utf-8'); self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(body))); [self.send_header(*e) for e in extra]; self.end_headers(); self.wfile.write(body)
    def log_message(self, f, *a): pass
    def do_POST(self):
        print('   PAGE', self.headers.get('Host'), self.rfile.read(int(self.headers.get('Content-Length', 0))).decode('utf-8', 'replace'), flush=True); self.page('')
    def do_GET(self):
        u = urllib.parse.urlsplit(self.path); q = dict(urllib.parse.parse_qsl(u.query)); p = u.path; host = self.headers.get('Host'); got = sorted(c.split('=')[0] for c in re.split('; *', self.headers.get('Cookie') or '') if c)
        print('   GET ', host + self.path, 'site=' + str(self.headers.get('Sec-Fetch-Site')), '<-', '[' + ' '.join(got) + ']', flush=True)
        other = host.replace('localhost', 'HERE').replace('127.0.0.1', 'localhost').replace('HERE', '127.0.0.1')
        if p == '/set': self.page("<h1>set</h1><script>document.cookie='js=1; path=/; max-age=31536000';document.cookie='js_session=1; path=/';localStorage.ban='42';sees('set')</script>", [cookie(n, 1, *v) for n, *v in VARIANTS])
        elif p == '/view': self.page("<h1>view</h1><script>sees('view')</script>")
        elif p == '/ban':
            time.sleep(float(q.get('delay', 0))); print('   BAN ', q['bid'], 'answered', flush=True)
            try: self.page("<h1>banned</h1><script>sees('ban')</script>", [cookie('lb_bid', q['bid'], YEAR)])
            except OSError as e: print('   BAN ', q['bid'], 'the browser is gone:', e, flush=True)
        elif p == '/redir': self.page('', [cookie('redirect', 1, YEAR), ('Location', '/view')], 302)
        elif p == '/fetch': self.page("<h1>fetch</h1><script>fetch('/api',{credentials:'include'}).then(function(){sees('fetch')})</script>")
        elif p == '/api': self.page('', [cookie('api', 1, YEAR)])
        elif p == '/host': self.page(f'<h1>host</h1><iframe src="http://{other}/frame?step={2 if "view" in q else 1}" width=600 height=300></iframe>')
        elif p == '/frame' and q.get('step') == '1':
            self.page("<h1>frame</h1><script>document.cookie='f_js=1; path=/; max-age=31536000';try{localStorage.ban='43'}catch(e){}setTimeout(function(){location.href='/frame?step=2'},1000)</script>",
                [cookie('f_legacy', 1, YEAR), cookie('f_none', 1, YEAR, 'None'), cookie('f_lax', 1, YEAR, 'Lax')])
        elif p == '/frame': self.page("<h1>frame</h1><script>sees('frame')</script>")
        elif p == '/js': self.page(JS)
        else: self.page('', code=404)
class S(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    def handle_error(self, *a): pass    # a browser killed in the middle of an answer
    def server_bind(self): socketserver.TCPServer.server_bind(self); self.server_name, self.server_port = 'localhost', self.server_address[1]
class S6(S): address_family = socket.AF_INET6
threading.Thread(target=S6(('::1', int(sys.argv[1])), H).serve_forever, daemon=True).start(); S(('0.0.0.0', int(sys.argv[1])), H).serve_forever()
