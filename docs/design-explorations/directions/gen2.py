#!/usr/bin/env python3
"""Five genuinely different mail-app layouts (shared icons and sample data only)."""
import html, pathlib, importlib.util
OUT = pathlib.Path(__file__).parent
spec = importlib.util.spec_from_file_location("g1", OUT/"gen.py"); g1 = importlib.util.module_from_spec(spec)
import sys; sys.argv=["x"]; spec.loader.exec_module(g1)
icon, MAILS, AV = g1.icon, g1.MAILS, g1.AV
E = html.escape
def av(n, size=36, r="50%"):
    return f'<span class="av" style="--av:{AV[sum(map(ord,n))%len(AV)]};width:{size}px;height:{size}px;border-radius:{r};font-size:{size*0.42:.0f}px">{n[0]}</span>'

COMMON = '''*{box-sizing:border-box;margin:0;padding:0}html,body{overflow-x:clip;height:100%}
body{background:var(--bg);color:var(--text);font:14px/1.45 "Adwaita Sans",system-ui,sans-serif;-webkit-font-smoothing:antialiased}
button,a{font:inherit;color:inherit;background:none;border:0;cursor:pointer;text-decoration:none}
:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
.i{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round;flex:none}.i.sm{width:15px;height:15px}
.av{display:grid;place-items:center;color:#fff;font-weight:600;background:var(--av);flex:none}
time,.tnum{font-variant-numeric:tabular-nums}.mut{color:var(--text-2)}
.ib{width:34px;height:34px;display:grid;place-items:center;border-radius:9px;color:var(--text-2)}.ib:hover{background:var(--hover);color:var(--text)}
.kbd{font:600 11px/1 "Adwaita Mono",monospace;padding:3px 6px;border-radius:5px;background:var(--chip);color:var(--text-2);border:1px solid var(--line)}
@media (prefers-reduced-motion:reduce){*{transition:none!important;animation:none!important}}'''
DARK = "--bg:#111113;--panel:#18181b;--raised:#222226;--hover:#26262b;--sel:#1e3252;--line:#2a2a2f;--chip:#232328;--text:#f2f2f5;--text-2:#a4a4ad;--text-3:#6c6c74;--accent:#5aa2ff;--flag:#ffb340"
LIGHT = "--bg:#f5f5f7;--panel:#ffffff;--raised:#ffffff;--hover:#ededf2;--sel:#dbe9ff;--line:#e2e2e8;--chip:#efeff3;--text:#1d1d1f;--text-2:#5e5e66;--text-3:#a2a2aa;--accent:#0a66d8;--flag:#c77700"

def doc(title, tokens, css, body):
    return f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{title}</title>
<style>/* Hallmark · app screen · {title} · shape: app screen */
:root{{{tokens}}}{COMMON}{css}</style></head><body>{body}</body></html>'''

# ---------- 1. Categories (Apple Mail macOS / iOS 18) ----------
def d1():
    cats = [("Primary",True,"#0a66d8","person"),("Transactions",False,"#2e7d4f","tag"),("Updates",False,"#7a4fb5","list"),("Promotions",False,"#c2410c","star")]
    seg = "".join(f'<button class="cat{" on" if on else ""}" style="--c:{c}">{icon(ic,"i sm")}<span>{t}</span></button>' for t,on,c,ic in cats)
    rows = "".join(f'''<li class="r{' sel' if i==0 else ''}{' un' if m[4] else ''}">{av(m[0],40)}<div class="t"><div class="l1"><b>{E(m[0])}</b><time>{m[3]}</time></div><div class="s">{E(m[1])}</div><div class="p">{E(m[2])}</div></div></li>''' for i,m in enumerate(MAILS[:8]))
    side = "".join(f'<a class="sb{" on" if on else ""}">{icon(ic)}<span>{t}</span><em>{n}</em></a>' for ic,t,n,on in [("inbox","All Inboxes","12",True),("person","Omar (Gmail)","9",False),("person","Work","3",False),("star","Flagged","3",False),("send","Sent","",False),("file","Drafts","1",False),("archive","Archive","",False),("trash","Trash","",False)])
    body = f'''<div class="win">
<header class="tbar"><div class="lights"></div><div class="tt"><b>All Inboxes</b><span class="mut">1,234 messages, 12 unread</span></div>
<div class="tools">{icon('send')} <span class="sep"></span>{icon('archive')}{icon('trash')}{icon('junk')} <span class="sep"></span>{icon('reply')}{icon('replyall')}{icon('move')}{icon('star')}</div>
<label class="search">{icon('search','i sm')}<span class="mut">Search</span></label></header>
<div class="body"><nav class="side"><div class="sh">Mailboxes</div>{side}<div class="sh">Smart mailboxes</div><a class="sb">{icon('clock')}<span>Today</span></a><a class="sb">{icon('file')}<span>Attachments</span></a></nav>
<section class="list"><div class="cats">{seg}</div><ul>{rows}</ul></section>
<article class="read"><div class="hd">{av("Sarah Chen",44)}<div><b>Sarah Chen</b><p class="mut">To: You · Cc: James Carter</p></div><time class="mut">Today, 9:41 AM</time></div>
<h1>Q2 Planning Update</h1><p>Hi team,</p><p>Here's the latest update on our Q2 planning. The roadmap and timelines are now available in the shared drive.</p><p>Please review the deck and share any feedback by end of day Friday.</p><p>Thanks,<br>Sarah</p>
<div class="att">{icon('file')}<span><b>Q2_Roadmap_Overview.pdf</b><small class="mut">PDF document, 2.4 MB</small></span></div></article></div></div>'''
    css = '''.win{height:100vh;display:flex;flex-direction:column}
.tbar{display:grid;grid-template-columns:250px 1fr auto 260px;align-items:center;gap:16px;height:56px;padding:0 16px;background:var(--panel);border-bottom:1px solid var(--line)}
.tt{display:flex;flex-direction:column;line-height:1.2}.tt b{font-size:15px}.tt span{font-size:12px}
.tools{display:flex;align-items:center;gap:14px;color:var(--text-2)}.sep{width:1px;height:20px;background:var(--line)}
.search{display:flex;align-items:center;gap:8px;height:32px;padding:0 10px;border-radius:9px;background:var(--chip)}
.body{flex:1;display:grid;grid-template-columns:250px 400px minmax(0,1fr);min-height:0}
.side{background:#eceef3;padding:12px 10px;border-right:1px solid var(--line)}.sh{font-size:12px;font-weight:600;color:var(--text-2);margin:14px 10px 6px}
.sb{display:flex;align-items:center;gap:10px;height:32px;padding:0 10px;border-radius:8px;color:var(--text)}.sb .i{color:var(--accent)}.sb em{margin-left:auto;font-style:normal;font-size:12px;color:var(--text-2)}
.sb.on{background:#d6dbe6}
.list{background:var(--panel);border-right:1px solid var(--line);overflow:hidden}
.cats{display:grid;grid-template-columns:repeat(4,1fr);gap:6px;padding:12px}
.cat{display:flex;flex-direction:column;align-items:center;gap:4px;padding:8px 4px;border-radius:12px;background:var(--chip);font-size:12px;color:var(--text-2)}
.cat .i{color:var(--c)}.cat.on{background:var(--c);color:#fff}.cat.on .i{color:#fff}
ul{list-style:none}.r{display:grid;grid-template-columns:40px minmax(0,1fr);gap:12px;padding:12px 16px;border-top:1px solid var(--line)}
.r.sel{background:var(--accent);border-radius:12px;margin:0 8px;padding:12px 8px;color:#fff}.r.sel .p,.r.sel time{color:#dbe9ff}
.t{min-width:0}.l1{display:flex;justify-content:space-between}.l1 time{font-size:12.5px;color:var(--text-2)}
.s,.p{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.p{color:var(--text-2);font-size:13px}
.r.un b::before{content:"";display:inline-block;width:8px;height:8px;border-radius:50%;background:var(--accent);margin-right:6px}
.r.sel.un b::before{background:#fff}
.read{background:var(--panel);padding:28px 48px;max-width:860px;overflow:hidden}
.hd{display:grid;grid-template-columns:44px 1fr auto;gap:12px;align-items:center;padding-bottom:18px;border-bottom:1px solid var(--line)}
.read h1{font-size:26px;letter-spacing:-.02em;margin:22px 0 16px}.read p{font-size:15px;line-height:1.6;margin-bottom:12px;max-width:62ch}
.att{display:flex;gap:12px;align-items:center;padding:12px 14px;border:1px solid var(--line);border-radius:12px;max-width:380px;margin-top:18px;color:var(--text-2)}.att span{display:flex;flex-direction:column;color:var(--text)}'''
    return doc("Categories", LIGHT, css, body)

# ---------- 2. Smart Inbox (Spark / HEY) ----------
def d2():
    people = "".join(f'''<li class="it{' un' if m[4] else ''}">{av(m[0],40)}<div class="t"><div class="l1"><b>{E(m[0])}</b><time>{m[3]}</time></div><div class="s">{E(m[1])}</div></div></li>''' for m in MAILS[:5] if m[0] not in ("Stripe",))
    bundle = lambda ic,name,cnt,who: f'<li class="bd">{icon(ic)}<div class="t"><b>{name} <span class="n tnum">{cnt}</span></b><div class="s mut">{who}</div></div>{icon("chevr","i sm")}</li>'
    body = f'''<header class="top"><b class="brand">{icon('mail')} Inbox</b><nav class="tabs"><a class="on">Smart</a><a>All</a><a>Unread</a><a>Flagged</a></nav><label class="search">{icon('search','i sm')}<span class="mut">Search mail, people, files</span><span class="kbd">/</span></label><button class="new">{icon('plus','i sm')} New</button></header>
<main class="col"><section><h2>People <span class="mut">5 new</span></h2><ul class="card">{people}</ul></section>
<section><h2>Bundles</h2><ul class="card">{bundle('list','Notifications','14','GitHub, Vercel, Google Calendar')}{bundle('star','Newsletters','6','Figma, The Verge, Smashing')}{bundle('tag','Receipts','3','Stripe, Amazon')}</ul></section>
<section><h2>Seen</h2><ul class="card dim">{''.join(f'<li class="it">{av(m[0],32)}<div class="t"><div class="l1"><span>{E(m[0])}</span><time>{m[3]}</time></div></div></li>' for m in MAILS[5:8])}</ul></section></main>
<div class="scrim"></div>
<article class="sheet"><div class="grab"></div><div class="shd">{av("Sarah Chen",44)}<div><b>Sarah Chen</b><p class="mut">to you, James Carter · 9:41 AM</p></div><span class="act">{icon('star')}{icon('archive')}{icon('clock')}{icon('more')}</span></div>
<h1>Q2 Planning Update</h1><p>Hi team,</p><p>Here's the latest update on our Q2 planning. The roadmap and timelines are now available in the shared drive.</p><p>Please review the deck and share any feedback by end of day Friday.</p><p>Thanks, Sarah</p>
<div class="att">{icon('file')}<span><b>Q2_Roadmap_Overview.pdf</b><small class="mut">2.4 MB</small></span></div>
<div class="quick"><span class="mut">Quick reply to Sarah…</span><span class="chips"><a>Thanks!</a><a>Sounds good</a><a>Will review Friday</a></span><button class="send">{icon('send','i sm')}</button></div></article>'''
    css = '''body{background:var(--bg)}
.top{display:grid;grid-template-columns:auto auto 1fr auto;gap:24px;align-items:center;height:60px;padding:0 28px;border-bottom:1px solid var(--line);background:var(--panel)}
.brand{display:flex;gap:8px;align-items:center;font-size:17px}.brand .i{color:var(--accent)}
.tabs{display:flex;gap:4px;background:var(--chip);padding:3px;border-radius:10px}.tabs a{padding:5px 12px;border-radius:8px;font-size:13px;color:var(--text-2)}.tabs a.on{background:var(--raised);color:var(--text);box-shadow:0 1px 2px #0004}
.search{justify-self:center;display:flex;align-items:center;gap:8px;width:420px;height:36px;padding:0 12px;border-radius:10px;background:var(--chip)}.search .kbd{margin-left:auto}
.new{display:flex;gap:6px;align-items:center;height:36px;padding:0 14px;border-radius:10px;background:var(--accent);color:#fff;font-weight:600}
.col{width:560px;margin:0 0 0 64px;padding:22px 0}
h2{font-size:13px;font-weight:600;color:var(--text-2);margin:18px 6px 8px;display:flex;justify-content:space-between}
.card{list-style:none;background:var(--panel);border-radius:14px;border:1px solid var(--line);overflow:hidden}
.it,.bd{display:grid;grid-template-columns:40px minmax(0,1fr);gap:12px;align-items:center;padding:12px 16px;border-top:1px solid var(--line)}.it:first-child,.bd:first-child{border-top:0}
.bd{grid-template-columns:24px minmax(0,1fr) 16px}.bd>.i{color:var(--accent)}
.l1{display:flex;justify-content:space-between}.l1 time{font-size:12.5px;color:var(--text-2)}.s{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-size:13.5px;color:var(--text-2)}
.it.un b{color:var(--text)}.it.un time{color:var(--accent)}
.n{font-weight:500;font-size:12px;padding:1px 7px;border-radius:999px;background:var(--sel);color:var(--accent)}
.dim{opacity:.7}.dim .it{grid-template-columns:32px 1fr;padding:8px 16px}
.scrim{display:none}
.sheet{position:fixed;right:28px;top:72px;width:720px;bottom:0;background:var(--panel);border-radius:18px 18px 0 0;padding:14px 40px;box-shadow:0 -10px 40px #000a}
.grab{width:40px;height:5px;border-radius:3px;background:var(--line);margin:0 auto 14px}
.shd{display:grid;grid-template-columns:44px 1fr auto;gap:12px;align-items:center}.act{display:flex;gap:14px;color:var(--text-2)}
.sheet h1{font-size:28px;letter-spacing:-.02em;margin:22px 0 14px}.sheet p{font-size:15.5px;line-height:1.6;margin-bottom:12px}
.att{display:flex;gap:12px;align-items:center;padding:12px 14px;border:1px solid var(--line);border-radius:12px;width:360px;color:var(--text-2)}.att span{display:flex;flex-direction:column;color:var(--text)}
.quick{position:absolute;left:40px;right:40px;bottom:22px;display:flex;align-items:center;gap:12px;padding:10px 10px 10px 16px;border:1px solid var(--line);border-radius:14px;background:var(--raised)}
.chips{display:flex;gap:6px;margin-left:auto}.chips a{font-size:12.5px;padding:5px 10px;border-radius:999px;background:var(--chip)}
.send{width:34px;height:34px;border-radius:10px;background:var(--accent);color:#fff;display:grid;place-items:center}'''
    return doc("Smart Inbox", DARK, css, body)

# ---------- 3. Conversations (chat-style) ----------
def d3():
    threads = "".join(f'''<li class="th{' on' if i==0 else ''}">{av(m[0],44)}<div class="t"><div class="l1"><b>{E(m[0])}</b><time>{m[3]}</time></div><div class="s">{E(m[1])}</div></div>{'<span class="badge">2</span>' if m[4] and i else ''}</li>''' for i,m in enumerate(MAILS[:8]))
    msgs = f'''<div class="day">Tuesday</div>
<div class="m in">{av("Sarah Chen",32)}<div class="bub"><div class="mh"><b>Sarah Chen</b><time>Tue 4:12 PM</time></div><p>Kicking off Q2 planning — can everyone send their priorities by Thursday?</p></div></div>
<div class="m out"><div class="bub"><div class="mh"><b>You</b><time>Tue 5:03 PM</time></div><p>Will do. Mine are mostly the onboarding work and the billing migration.</p></div></div>
<div class="day">Today</div>
<div class="m in">{av("Sarah Chen",32)}<div class="bub big"><div class="mh"><b>Sarah Chen</b><span class="mut">to you, James Carter</span><time>9:41 AM</time></div><h3>Q2 Planning Update</h3><p>Hi team, here's the latest update on our Q2 planning. The roadmap and timelines are now available in the shared drive.</p><p>Please review the deck and share any feedback by end of day Friday.</p><div class="att">{icon('file')}<span><b>Q2_Roadmap_Overview.pdf</b><small class="mut">2.4 MB</small></span>{icon('down','i sm')}</div></div></div>
<div class="m in">{av("James Carter",32)}<div class="bub"><div class="mh"><b>James Carter</b><time>9:58 AM</time></div><p>Thanks Sarah — the timeline for the billing migration looks tight. Can we talk Thursday?</p></div></div>'''
    body = f'''<div class="app"><aside class="left"><header class="lh"><b>Conversations</b><span class="hb"><button class="ib">{icon('search')}</button><button class="ib">{icon('plus')}</button></span></header>
<div class="filters"><a class="on">All</a><a>People</a><a>Groups</a><a>Unread</a></div><ul>{threads}</ul></aside>
<main class="conv"><header class="ch"><div class="who">{av("Sarah Chen",36)}<div><b>Q2 Planning Update</b><p class="mut">Sarah Chen, James Carter, you · 4 messages</p></div></div><span class="hb">{icon('star')}{icon('archive')}{icon('clock')}{icon('more')}</span></header>
<div class="stream">{msgs}</div>
<footer class="composer"><button class="ib">{icon('plus')}</button><div class="field mut">Reply to all…</div><button class="ib">{icon('file')}</button><button class="sendb">{icon('send','i sm')} Send</button></footer></main>
<aside class="info"><div class="pc">{av("Sarah Chen",64)}<b>Sarah Chen</b><span class="mut">sarah.chen@acme.com</span><span class="mut">Product lead, Acme</span></div><h4>Shared files</h4><div class="fl">{icon('file')} Q2_Roadmap_Overview.pdf</div><div class="fl">{icon('file')} Budget_v3.xlsx</div><h4>Next meeting</h4><div class="fl">{icon('cal')} Product Sync · 10:00 AM</div></aside></div>'''
    css = '''.app{display:grid;grid-template-columns:340px minmax(0,1fr) 280px;height:100vh}
.left{background:var(--panel);border-right:1px solid var(--line);overflow:hidden}.lh{display:flex;justify-content:space-between;align-items:center;height:60px;padding:0 16px;font-size:19px}.hb{display:flex;gap:6px;align-items:center;color:var(--text-2)}
.filters{display:flex;gap:6px;padding:0 16px 10px}.filters a{font-size:12.5px;padding:5px 11px;border-radius:999px;background:var(--chip);color:var(--text-2)}.filters a.on{background:var(--accent);color:#fff}
ul{list-style:none}.th{display:grid;grid-template-columns:44px minmax(0,1fr) auto;gap:12px;align-items:center;padding:10px 16px;margin:0 8px;border-radius:12px}.th.on{background:var(--sel)}
.l1{display:flex;justify-content:space-between}.l1 time{font-size:12px;color:var(--text-2)}.s{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;color:var(--text-2);font-size:13.5px}
.badge{font-size:11px;font-weight:700;min-width:20px;height:20px;border-radius:10px;background:var(--accent);color:#fff;display:grid;place-items:center}
.conv{display:flex;flex-direction:column;background:var(--bg);min-width:0}.ch{display:flex;justify-content:space-between;align-items:center;height:64px;padding:0 22px;border-bottom:1px solid var(--line);background:var(--panel)}
.who{display:flex;gap:12px;align-items:center}.who p{font-size:12.5px}
.stream{flex:1;overflow:hidden;padding:18px 40px;display:flex;flex-direction:column;gap:14px}
.day{align-self:center;font-size:12px;color:var(--text-2);padding:3px 12px;border-radius:999px;background:var(--chip)}
.m{display:flex;gap:10px;align-items:flex-end;max-width:640px}.m.out{align-self:flex-end}
.bub{background:var(--panel);border:1px solid var(--line);border-radius:18px 18px 18px 6px;padding:10px 14px}.m.out .bub{background:var(--accent);border-color:var(--accent);color:#fff;border-radius:18px 18px 6px 18px}.m.out .mh time,.m.out .mh b{color:#e6f0ff}
.mh{display:flex;gap:8px;align-items:baseline;font-size:12.5px;margin-bottom:3px}.mh time{color:var(--text-2);margin-left:auto}
.bub p{font-size:14.5px;line-height:1.5;margin-top:4px}.bub.big h3{font-size:17px;margin:6px 0}
.att{display:flex;gap:10px;align-items:center;margin-top:10px;padding:10px 12px;border-radius:12px;background:var(--raised);color:var(--text-2)}.att span{flex:1;display:flex;flex-direction:column;color:var(--text)}
.composer{display:flex;gap:10px;align-items:center;margin:0 22px 18px;padding:8px;border-radius:16px;background:var(--panel);border:1px solid var(--line)}.field{flex:1;padding:0 6px}
.sendb{display:flex;gap:6px;align-items:center;height:34px;padding:0 14px;border-radius:11px;background:var(--accent);color:#fff;font-weight:600}
.info{background:var(--panel);border-left:1px solid var(--line);padding:24px 18px}.pc{display:flex;flex-direction:column;align-items:center;gap:4px;padding-bottom:18px;border-bottom:1px solid var(--line)}.pc b{font-size:16px;margin-top:8px}.pc span{font-size:13px}
.info h4{font-size:12.5px;color:var(--text-2);margin:18px 0 8px}.fl{display:flex;gap:10px;align-items:center;font-size:13.5px;padding:8px 6px}.fl .i{color:var(--accent)}'''
    return doc("Conversations", LIGHT, css, body)

# ---------- 4. Triage Board (kanban) ----------
def d4():
    def card(m, extra=""):
        return f'''<div class="card{' un' if m[4] else ''}"><div class="ch">{av(m[0],24)}<b>{E(m[0])}</b></div><div class="cs">{E(m[1])}</div><div class="cp">{E(m[2])}</div><div class="cf"><time>{m[3]}</time>{extra}</div></div>'''
    cols = [("Inbox",MAILS[1:4],"inbox",""),("To reply",[MAILS[0],MAILS[4]],"reply",""),("Waiting",[MAILS[6]],"clock",'<div class="due">Follow up Thu</div>'),("Snoozed",[MAILS[7]],"clock",'<div class="due">Back Mon 8:00</div>'),("Done",[MAILS[5],MAILS[8]],"archive","")]
    board = "".join(f'''<section class="col"><header>{icon(ic,"i sm")}<b>{t}</b><span class="n tnum">{len(ms)}</span><button class="ib sm">{icon('plus','i sm')}</button></header>{''.join(card(m, ex) for m in ms)}</section>''' for t,ms,ic,ex in cols)
    body = f'''<header class="top"><b class="brand">{icon('mail')} Triage</b><div class="views"><a>List</a><a class="on">Board</a><a>Calendar</a></div><label class="search">{icon('search','i sm')}<span class="mut">Search</span></label><span class="acct">{av("Omar",30)}</span></header>
<main class="board">{board}</main>
<aside class="drawer"><header class="dh"><span class="mut">To reply</span><span class="hb">{icon('archive')}{icon('clock')}{icon('more')}<button class="ib">{icon('chevr')}</button></span></header>
<h1>Q2 Planning Update</h1><div class="who">{av("Sarah Chen",40)}<div><b>Sarah Chen</b><p class="mut">to you, James Carter · Today 9:41 AM</p></div></div>
<p>Hi team,</p><p>Here's the latest update on our Q2 planning. The roadmap and timelines are now available in the shared drive.</p><p>Please review the deck and share any feedback by end of day Friday.</p>
<div class="att">{icon('file')}<span><b>Q2_Roadmap_Overview.pdf</b><small class="mut">2.4 MB</small></span></div>
<div class="move"><span class="mut">Move to</span><a>Waiting</a><a>Snooze</a><a class="pri">Done</a></div></aside>'''
    css = '''.top{display:grid;grid-template-columns:auto auto 1fr auto;gap:22px;align-items:center;height:58px;padding:0 24px;border-bottom:1px solid var(--line);background:var(--panel)}
.brand{display:flex;gap:8px;align-items:center;font-size:17px}.brand .i{color:var(--accent)}
.views{display:flex;gap:4px;background:var(--chip);padding:3px;border-radius:10px}.views a{padding:5px 12px;border-radius:8px;font-size:13px;color:var(--text-2)}.views a.on{background:var(--raised);color:var(--text)}
.search{justify-self:end;display:flex;gap:8px;align-items:center;width:300px;height:34px;padding:0 12px;border-radius:10px;background:var(--chip)}
.board{display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:14px;padding:18px 24px;margin-right:470px;height:calc(100vh - 58px)}
.col{background:var(--panel);border-radius:14px;padding:10px;display:flex;flex-direction:column;gap:8px;border:1px solid var(--line)}
.col header{display:flex;align-items:center;gap:8px;padding:4px 4px 6px;color:var(--text-2)}.col header b{color:var(--text);font-size:13.5px}.n{font-size:12px}.col .ib.sm{width:26px;height:26px;margin-left:auto}
.card{background:var(--raised);border:1px solid var(--line);border-radius:12px;padding:10px 12px;display:flex;flex-direction:column;gap:3px}
.card.un{border-left:3px solid var(--accent)}.ch{display:flex;gap:8px;align-items:center;font-size:12.5px;min-width:0}.ch b{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;min-width:0}.ch time{margin-left:auto;color:var(--text-2);white-space:nowrap;flex:none}
.cs{font-weight:600;font-size:13.5px}.cp{font-size:12.5px;color:var(--text-2);display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}
.due{font-size:11.5px;color:var(--flag)}.cf{display:flex;justify-content:space-between;align-items:center;margin-top:4px;font-size:11.5px;color:var(--text-2)}
.drawer{position:fixed;top:58px;right:0;bottom:0;width:460px;background:var(--panel);border-left:1px solid var(--line);padding:0 28px;box-shadow:-12px 0 32px #0006}
.dh{display:flex;justify-content:space-between;align-items:center;height:56px}.hb{display:flex;gap:12px;align-items:center;color:var(--text-2)}
.drawer h1{font-size:24px;letter-spacing:-.02em;margin:6px 0 14px}.who{display:flex;gap:12px;align-items:center;padding-bottom:16px;border-bottom:1px solid var(--line);margin-bottom:16px}.who p{font-size:12.5px}
.drawer p{font-size:15px;line-height:1.6;margin-bottom:12px}.att{display:flex;gap:12px;align-items:center;padding:12px;border:1px solid var(--line);border-radius:12px;color:var(--text-2)}.att span{display:flex;flex-direction:column;color:var(--text)}
.move{position:absolute;left:28px;right:28px;bottom:22px;display:flex;gap:8px;align-items:center}.move a{padding:8px 14px;border-radius:10px;background:var(--chip);font-size:13.5px}.move a.pri{background:var(--accent);color:#fff;margin-left:auto}.move span{margin-right:4px}'''
    return doc("Triage Board", DARK, css, body)

# ---------- 5. Command Center (Superhuman-like) ----------
def d5():
    rows = "".join(f'''<li class="r{' cur' if i==1 else ''}{' un' if m[4] else ''}"><span class="from">{E(m[0])}</span><span class="sub"><b>{E(m[1])}</b> <span class="mut">{E(m[2])}</span></span>{'<span class="lbl">Work</span>' if i in (0,4,6) else '<span></span>'}<time>{m[3]}</time></li>''' for i,m in enumerate(MAILS))
    body = f'''<header class="top"><nav class="split"><a class="on">Important <span class="tnum">8</span></a><a>Other <span class="tnum">31</span></a><a>Calendar</a><a>Snoozed</a><a>Done</a></nav><span class="hint"><span class="kbd">⌘K</span> Commands</span></header>
<main class="main"><div class="hl"><h1>Important</h1><span class="mut tnum">8 to process</span></div><ul class="rows">{rows}</ul>
<footer class="keys"><span><span class="kbd">J</span><span class="kbd">K</span> move</span><span><span class="kbd">E</span> done</span><span><span class="kbd">R</span> reply</span><span><span class="kbd">H</span> snooze</span><span><span class="kbd">/</span> search</span></footer></main>
<div class="scrim"></div>
<div class="palette"><div class="pin">{icon('search')}<span>snooze until</span><span class="caret"></span></div><ul>
<li class="on">{icon('clock')}<span>Snooze until tomorrow morning</span><span class="kbd">H</span></li><li>{icon('clock')}<span>Snooze until next week</span><span class="kbd">⇧H</span></li><li>{icon('cal')}<span>Snooze until a date…</span></li><li>{icon('archive')}<span>Mark done</span><span class="kbd">E</span></li><li>{icon('reply')}<span>Reply all</span><span class="kbd">⇧R</span></li></ul></div>'''
    css = '''body{background:#0e0e10}
.top{display:flex;justify-content:space-between;align-items:center;height:56px;padding:0 40px}
.split{display:flex;gap:26px}.split a{font-size:14.5px;color:var(--text-2);padding:16px 0;border-bottom:2px solid transparent}.split a.on{color:var(--text);border-color:var(--accent);font-weight:600}.split .tnum{color:var(--text-3);font-size:13px;margin-left:4px}
.hint{display:flex;gap:8px;align-items:center;color:var(--text-2);font-size:13px}
.main{max-width:1180px;margin:0 auto;padding:10px 40px}
.hl{display:flex;align-items:baseline;gap:16px;margin:14px 0 12px}.hl h1{font-size:30px;letter-spacing:-.02em}
.rows{list-style:none}.r{display:grid;grid-template-columns:200px minmax(0,1fr) 70px 90px;gap:20px;align-items:center;height:50px;padding:0 16px;border-radius:10px;color:var(--text-2)}
.r.un .from,.r.un b{color:var(--text);font-weight:700}.r .from{color:var(--text);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.sub{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.sub b{color:var(--text);font-weight:500}
.r time{text-align:right;font-size:13px}.r.cur{background:var(--sel);box-shadow:inset 3px 0 0 var(--accent)}
.lbl{font-size:11.5px;padding:2px 8px;border-radius:999px;background:#2a2340;color:#c7b6ff;justify-self:start}
.keys{display:flex;gap:22px;justify-content:center;margin-top:26px;color:var(--text-2);font-size:13px}.keys .kbd{margin-right:3px}
.scrim{position:fixed;inset:0;background:#0007}
.palette{position:fixed;top:170px;left:50%;width:620px;margin-left:-310px;background:#1c1c20;border:1px solid var(--line);border-radius:16px;box-shadow:0 24px 60px #000c;overflow:hidden}
.pin{display:flex;gap:12px;align-items:center;height:58px;padding:0 18px;font-size:17px;border-bottom:1px solid var(--line)}.caret{width:2px;height:22px;background:var(--accent);margin-left:-8px}
.palette ul{list-style:none;padding:8px}.palette li{display:flex;gap:12px;align-items:center;height:44px;padding:0 12px;border-radius:10px;color:var(--text-2)}.palette li span:nth-child(2){flex:1;color:var(--text)}
.palette li.on{background:var(--sel)}.palette li.on .i{color:var(--accent)}'''
    return doc("Command Center", DARK, css, body)

names = ["categories","smart-inbox","conversations","triage-board","command-center"]
for i,(f,nm) in enumerate(zip((d1,d2,d3,d4,d5),names),1):
    (OUT/f"layout-{i}-{nm}.html").write_text(f())
print("ok")

# ---------- 6. Hybrid: Categories + Smart Inbox ----------
def d6(dark=False):
    cats = [("Primary",True,"person"),("Transactions",False,"tag"),("Updates",False,"list"),("Promotions",False,"star")]
    seg = "".join(f'<button class="cat{" on" if on else ""}"><span>{t}</span>{"<em class=tnum>5</em>" if on else ""}</button>' for t,on,ic in cats)
    people = "".join(f'''<li class="r{' sel' if i==0 else ''}{' un' if m[4] else ''}">{av(m[0],40)}<div class="t"><div class="l1"><b>{E(m[0])}</b><time>{m[3]}</time></div><div class="s">{E(m[1])}</div><div class="p">{E(m[2])}</div></div></li>''' for i,m in enumerate([MAILS[0],MAILS[1],MAILS[2],MAILS[4],MAILS[6]]))
    bundle = lambda ic,name,cnt,who: f'<li class="bd">{icon(ic)}<div class="t"><div class="l1"><b>{name}</b><span class="n tnum">{cnt}</span></div><div class="p">{who}</div></div>{icon("chevr","i sm")}</li>'
    side = "".join(f'<a class="sb{" on" if on else ""}">{icon(ic)}<span>{t}</span><em>{n}</em></a>' for ic,t,n,on in [("inbox","Inbox","12",True),("star","Flagged","3",False),("clock","Snoozed","2",False),("send","Sent","",False),("file","Drafts","1",False),("archive","Archive","",False),("trash","Trash","",False)])
    accts = "".join(f'<a class="sb">{av(n,20)}<span>{n}</span></a>' for n in ("Omar (Gmail)","Work"))
    body = f'''<div class="win">
<header class="tbar"><b class="brand">{icon('mail')} Mail</b><div class="tt"><b>Inbox</b><span class="mut tnum">1,234 messages, 12 unread</span></div>
<div class="tools"><button class="ib">{icon('archive')}</button><button class="ib">{icon('trash')}</button><button class="ib">{icon('clock')}</button><span class="sep"></span><button class="ib">{icon('reply')}</button><button class="ib">{icon('replyall')}</button><button class="ib">{icon('move')}</button><button class="ib">{icon('star')}</button></div>
<label class="search">{icon('search','i sm')}<span class="mut">Search mail, people, files</span><span class="kbd">/</span></label><button class="new">{icon('plus','i sm')} New</button></header>
<div class="body"><nav class="side"><div class="sh">Mailboxes</div>{side}<div class="sh">Accounts</div>{accts}<div class="quota"><span class="mut">2.1 GB of 50 GB used</span><div class="bar"><span></span></div></div></nav>
<section class="list"><div class="cats">{seg}</div><div class="lh">People</div><ul>{people}</ul>
<div class="lh">Bundles</div><ul class="bds">{bundle('list','Notifications','14','GitHub, Vercel, Google Calendar')}{bundle('star','Newsletters','6','Figma, The Verge, Smashing')}{bundle('tag','Receipts','3','Stripe, Amazon')}</ul></section>
<article class="read"><div class="rin"><div class="hd">{av("Sarah Chen",44)}<div><b>Sarah Chen</b> <span class="mut">&lt;sarah.chen@acme.com&gt;</span><p class="mut">To: You · Cc: James Carter</p></div><div class="meta"><time class="mut">Today at 9:41 AM</time><button class="ib on">{icon('star')}</button></div></div>
<h1>Q2 Planning Update</h1><p>Hi team,</p><p>Here's the latest update on our Q2 planning. The roadmap and timelines are now available in the shared drive.</p><p>Please review the deck and share any feedback by end of day Friday.</p><p>Thanks,<br>Sarah</p>
<div class="att">{icon('file')}<span><b>Q2_Roadmap_Overview.pdf</b><small class="mut">PDF · 2.4 MB</small></span><button class="ib">{icon('down')}</button></div></div>
<div class="quick"><span class="mut">Reply to Sarah…</span><span class="chips"><a>Thanks!</a><a>Sounds good</a><a>Will review Friday</a></span><button class="send">{icon('send','i sm')}</button></div></article></div></div>'''
    css = '''.win{height:100vh;display:flex;flex-direction:column}
.tbar{display:grid;grid-template-columns:226px 360px 1fr 330px auto;align-items:center;gap:14px;height:58px;padding:0 16px;background:var(--panel);border-bottom:1px solid var(--line)}
.brand{display:flex;gap:8px;align-items:center;font-size:16px}.brand .i{color:var(--accent)}
.tt{display:flex;flex-direction:column;line-height:1.2;padding-left:6px}.tt b{font-size:16px;letter-spacing:-.01em}.tt span{font-size:12px}
.tools{display:flex;align-items:center;gap:2px}.sep{width:1px;height:20px;background:var(--line);margin:0 6px}
.search{display:flex;align-items:center;gap:8px;height:34px;padding:0 10px;border-radius:10px;background:var(--chip)}.search .kbd{margin-left:auto}
.new{display:flex;gap:6px;align-items:center;height:34px;padding:0 14px;border-radius:10px;background:var(--accent);color:#fff;font-weight:600}
.body{flex:1;display:grid;grid-template-columns:240px 400px minmax(0,1fr);min-height:0}
.side{background:var(--side);padding:12px 10px;border-right:1px solid var(--line);display:flex;flex-direction:column}.sh{font-size:12px;font-weight:600;color:var(--text-2);margin:14px 10px 6px}
.sb{display:flex;align-items:center;gap:10px;height:32px;padding:0 10px;border-radius:8px}.sb .i{color:var(--accent)}.sb em{margin-left:auto;font-style:normal;font-size:12px;color:var(--text-2)}.sb.on{background:var(--sel)}
.quota{margin-top:auto;padding:12px 10px 4px;font-size:12px}.bar{height:4px;border-radius:2px;background:var(--line);margin-top:6px}.bar span{display:block;width:8%;height:100%;border-radius:2px;background:var(--accent)}
.list{background:var(--panel);border-right:1px solid var(--line);overflow:hidden}
.cats{display:grid;grid-template-columns:1.15fr 1.3fr 1fr 1.2fr;gap:2px;margin:12px;padding:3px;border-radius:11px;background:var(--chip)}
.cat{position:relative;display:flex;align-items:center;justify-content:center;gap:5px;height:30px;border-radius:8px;font-size:12.5px;white-space:nowrap;color:var(--text-2)}.cat.on{background:var(--raised);color:var(--text);box-shadow:0 1px 2px #0003}.cat.on .i{color:var(--accent)}
.cat em{font-style:normal;font-size:10.5px;padding:0 5px;border-radius:999px;background:var(--accent);color:#fff}
.lh{font-size:12px;font-weight:600;color:var(--text-2);padding:8px 18px 6px}
ul{list-style:none}.r,.bd{display:grid;grid-template-columns:40px minmax(0,1fr);gap:12px;padding:11px 16px;border-top:1px solid var(--line)}
.r.sel{background:var(--sel);box-shadow:inset 3px 0 0 var(--accent)}
.t{min-width:0}.l1{display:flex;justify-content:space-between;align-items:center}.l1 time{font-size:12.5px;color:var(--text-2)}.r.un .l1 time{color:var(--accent)}
.r.un b::before{content:"";display:inline-block;width:8px;height:8px;border-radius:50%;background:var(--accent);margin-right:7px;vertical-align:1px}
.s,.p{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.s{font-size:13.5px}.p{color:var(--text-2);font-size:13px}
.bd{grid-template-columns:40px minmax(0,1fr) 16px;align-items:center}.bd>.i:first-child{justify-self:center;color:var(--accent)}.bd>.i:last-child{color:var(--text-3)}
.n{font-size:11.5px;padding:1px 8px;border-radius:999px;background:var(--sel);color:var(--accent)}
.read{position:relative;background:var(--panel);overflow:hidden}.rin{max-width:780px;padding:26px 44px}
.hd{display:grid;grid-template-columns:44px 1fr auto;gap:12px;align-items:start;padding-bottom:16px;border-bottom:1px solid var(--line)}.hd p{font-size:13px;margin-top:2px}
.meta{display:flex;flex-direction:column;align-items:flex-end;gap:4px;font-size:13px}.ib.on{color:var(--flag)}.ib.on .i{fill:currentColor}
.read h1{font-size:26px;letter-spacing:-.02em;margin:20px 0 14px}.read p{font-size:15px;line-height:1.6;margin-bottom:12px;max-width:62ch}
.att{display:flex;gap:12px;align-items:center;padding:12px 10px 12px 14px;border:1px solid var(--line);border-radius:12px;max-width:400px;margin-top:16px;color:var(--text-2)}.att span{flex:1;display:flex;flex-direction:column;color:var(--text)}
.quick{position:absolute;left:44px;right:44px;bottom:20px;max-width:780px;display:flex;align-items:center;gap:12px;padding:8px 8px 8px 16px;border:1px solid var(--line);border-radius:14px;background:var(--raised)}
.chips{display:flex;gap:6px;margin-left:auto}.chips a{font-size:12.5px;padding:5px 10px;border-radius:999px;background:var(--chip)}
.send{width:34px;height:34px;border-radius:10px;background:var(--accent);color:#fff;display:grid;place-items:center}'''
    tokens = (DARK+";--side:#141416") if dark else (LIGHT+";--side:#eceef3")
    return doc("Hybrid: Categories + Smart Inbox" + (" (dark)" if dark else ""), tokens, css, body)

(OUT/"layout-6-hybrid-light.html").write_text(d6(False))
(OUT/"layout-6-hybrid-dark.html").write_text(d6(True))
