#!/usr/bin/env python3
"""Generate five design-direction mockups of the mail app from one structure."""
import html, pathlib, sys
OUT = pathlib.Path(__file__).parent

ICONS = {
 "mail": '<path d="M3 6.5h18v11H3z"/><path d="M3 7l9 6 9-6"/>',
 "search": '<circle cx="11" cy="11" r="6"/><path d="M20 20l-4.5-4.5"/>',
 "cal": '<rect x="3.5" y="5" width="17" height="15" rx="2"/><path d="M3.5 10h17M8 3v4M16 3v4"/>',
 "person": '<circle cx="12" cy="9" r="3.5"/><path d="M5 20c1.2-3.6 4-5 7-5s5.8 1.4 7 5"/>',
 "list": '<path d="M9 6h11M9 12h11M9 18h11"/><circle cx="4.5" cy="6" r="1"/><circle cx="4.5" cy="12" r="1"/><circle cx="4.5" cy="18" r="1"/>',
 "trash": '<path d="M4 7h16M9 7V4.5h6V7M6.5 7l1 13h9l1-13"/>',
 "gear": '<circle cx="12" cy="12" r="3"/><path d="M12 3v2.5M12 18.5V21M3 12h2.5M18.5 12H21M5.6 5.6l1.8 1.8M16.6 16.6l1.8 1.8M5.6 18.4l1.8-1.8M16.6 7.4l1.8-1.8"/>',
 "inbox": '<path d="M3.5 13.5l2.5-8h12l2.5 8v5h-17z"/><path d="M3.5 13.5h5l1 2h5l1-2h5"/>',
 "star": '<path d="M12 4l2.4 5 5.4.6-4 3.7 1.1 5.4L12 16l-4.9 2.7 1.1-5.4-4-3.7 5.4-.6z"/>',
 "clock": '<circle cx="12" cy="12" r="8"/><path d="M12 7.5V12l3 2"/>',
 "send": '<path d="M4 12l16-8-6 16-2.5-6.5z"/>',
 "folder": '<path d="M3.5 7V18.5h17V8.5h-9l-2-2h-6z"/>',
 "junk": '<circle cx="12" cy="12" r="8"/><path d="M12 7.5v5M12 15.5v.5"/>',
 "archive": '<rect x="3.5" y="4.5" width="17" height="4" rx="1"/><path d="M5 8.5v11h14v-11M10 12h4"/>',
 "reply": '<path d="M10 7L5 12l5 5"/><path d="M5 12h9a5 5 0 015 5v1"/>',
 "replyall": '<path d="M12 7L7 12l5 5M8 7L3 12l5 5"/><path d="M7 12h8a5 5 0 015 5v1"/>',
 "tag": '<path d="M4 4h7l9 9-7 7-9-9z"/><circle cx="8" cy="8" r="1.2"/>',
 "move": '<path d="M3.5 7V18.5h17V8.5h-9l-2-2h-6z"/><path d="M10 13.5h5M13 11.5l2 2-2 2"/>',
 "mark": '<rect x="5" y="5" width="14" height="14" rx="2"/>',
 "more": '<circle cx="12" cy="5.5" r="1"/><circle cx="12" cy="12" r="1"/><circle cx="12" cy="18.5" r="1"/>',
 "plus": '<path d="M12 5v14M5 12h14"/>',
 "chev": '<path d="M7 10l5 5 5-5"/>',
 "chevr": '<path d="M10 7l5 5-5 5"/>',
 "refresh": '<path d="M19 12a7 7 0 11-2-4.9"/><path d="M19 4v4h-4"/>',
 "filter": '<path d="M4 6h16l-6 7v5l-4 2v-7z"/>',
 "file": '<path d="M7 3.5h7l4 4V20.5H7z"/><path d="M14 3.5v4h4M9.5 13h6M9.5 16h6"/>',
 "down": '<path d="M12 4v12M7 11l5 5 5-5M5 20h14"/>',
}
def icon(n, cls="i"):
    return f'<svg class="{cls}" viewBox="0 0 24 24" aria-hidden="true">{ICONS[n]}</svg>'

MAILS = [
 ("Sarah Chen","Q2 Planning Update","Hi team, here's the latest update on our Q2 planning and the roadmap.","9:41 AM",True,False,True),
 ("James Carter","Re: Budget Review","Thanks for the feedback. I've updated the sheet with the new totals.","Yesterday",False,True,False),
 ("Mariana Silva","Design System v2.3","The new component library is now live. Check it out when you can.","Yesterday",True,False,False),
 ("David Lee","Re: Travel Itinerary","Looks good! Just one small change on the return flight time.","May 21",False,False,False),
 ("Amelia Patel","Monthly Report — May","Please find attached the report for this month, with notes.","May 20",True,False,True),
 ("Stripe","Your payout is on the way","Good news — your payout has been sent to your bank account.","May 19",False,False,False),
 ("Thomas Berger","Re: API Integration","I've pushed the latest changes to the feature branch for review.","May 18",False,True,False),
 ("Lisa Nicholson","Coffee next week?","Are you free for a quick catch-up next Wednesday afternoon?","May 16",False,False,False),
 ("Events Team","Conference schedule","Here is the final schedule and your session room assignment.","May 15",False,False,False),
]
AV = ["#3366a3","#6f4a9e","#9c3d68","#a3482d","#2e7356","#1d6b7c","#56606e","#86582a"]

def row(i,m,sel):
    n,s,p,d,unread,flag,att = m
    a = AV[sum(map(ord,n))%len(AV)]
    return f'''<li class="row{' sel' if sel else ''}{' unread' if unread else ''}" tabindex="0">
  <span class="dot" aria-label="{'Unread' if unread else 'Read'}"></span>
  <span class="av" style="--av:{a}">{n[0]}</span>
  <span class="rtext"><span class="r1"><b class="from">{html.escape(n)}</b>{icon('file','i att') if att else ''}<time>{d}</time></span>
  <span class="subj">{html.escape(s)}</span><span class="prev">{html.escape(p)}</span></span>
  <button class="star{' on' if flag else ''}" aria-label="Star">{icon('star','i')}</button>
</li>'''

def nav(items):
    return "".join(f'<a class="nav{" cur" if c else ""}" href="#">{icon(ic)}<span>{t}</span>{f"<em>{n}</em>" if n else ""}</a>' for ic,t,n,c in items)

def page(d):
    rows = "".join(row(i,m,i==0) for i,m in enumerate(MAILS))
    fav = nav([("inbox","Inbox","12",True),("star","Starred","3",False),("clock","Snoozed","2",False),("send","Sent","",False)])
    boxes = nav([("folder","Personal","8",False),("folder","Receipts","2",False),("folder","Travel","3",False),("folder","Work","17",False),("folder","Acme Corp","9",False)])
    other = nav([("junk","Junk","3",False),("trash","Trash","",False),("archive","Archive","",False)])
    myday = f'''<aside class="myday" aria-label="My Day">
  <header class="phead"><h2>My Day {icon('chev','i sm')}</h2><button class="ib" aria-label="More">{icon('more')}</button></header>
  <h3 class="sec">Calendar</h3>
  <ul class="events">
   <li><time>10:00 AM</time><span><b>Product Sync</b><small>30 min</small></span></li>
   <li><time>12:00 PM</time><span><b>Lunch with Alex</b><small>1 hr</small></span></li>
   <li><time>2:00 PM</time><span><b>Design Review</b><small>45 min</small></span></li>
  </ul>
  <h3 class="sec">Reminders</h3>
  <ul class="todos">
   <li><span class="cb on"></span>Review Q2 roadmap</li>
   <li><span class="cb"></span>Send feedback on wireframes</li>
   <li><span class="cb"></span>Book travel for June offsite</li>
  </ul>
  <button class="link">{icon('plus','i sm')} Add reminder</button>
  <div class="focus"><h3 class="sec">Focus</h3><div class="track"><span style="width:56%"></span><i style="left:56%"></i></div><div class="frow"><button class="link">Start</button><span class="tnum">2h 15m</span></div></div>
  <blockquote class="quote"><p>The best way to predict the future is to create it.</p><cite>Peter Drucker</cite></blockquote>
</aside>'''
    myday_html = "" if d.get("no_myday") else myday
    return f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{d["title"]}</title>
<style>
/* Hallmark · app screen · direction: {d["title"]} · shape: app screen
   critique: one accent for selection and the primary action; labels sentence case; panes share one radius per level. */
:root{{ {d["tokens"]} }}
{BASE}
{d.get("css","")}
</style></head>
<body class="{d['cls']}">
<div class="app">
 <nav class="rail" aria-label="Apps">
  <span class="logo">{icon('mail')}</span>
  <a class="rb cur" href="#" aria-label="Mail">{icon('mail')}</a><a class="rb" href="#" aria-label="Search">{icon('search')}</a>
  <a class="rb" href="#" aria-label="Calendar">{icon('cal')}</a><a class="rb" href="#" aria-label="Contacts">{icon('person')}</a>
  <a class="rb" href="#" aria-label="Tasks">{icon('list')}</a><a class="rb" href="#" aria-label="Trash">{icon('trash')}</a>
  <a class="rb gear" href="#" aria-label="Settings">{icon('gear')}</a>
 </nav>
 <aside class="side" aria-label="Mailboxes">
  <header class="phead"><h2>{icon('mail','i acc')} Mail</h2><span class="hb"><button class="ib" aria-label="New message">{icon('plus')}</button><button class="ib" aria-label="Collapse">{icon('chevr')}</button></span></header>
  <h3 class="sec">Favorites</h3>{fav}
  <h3 class="sec">Mailboxes</h3>{boxes}
  <h3 class="sec">Other</h3>{other}
  {d.get("side_extra","")}
  <footer class="quota"><b>omar@example.com</b><small>2.1 GB of 50 GB used</small><div class="bar"><span></span></div></footer>
 </aside>
 <section class="list" aria-label="Messages">
  <header class="lhead"><h1>Inbox {icon('chev','i sm')}</h1><span class="count tnum">1,234 messages</span></header>
  <div class="ltools"><button class="ib" aria-label="Refresh">{icon('refresh')}</button><button class="txt">Sort by: Date {icon('chev','i sm')}</button><button class="ib" aria-label="Filter">{icon('filter')}</button></div>
  <ul class="rows">{rows}</ul>
 </section>
 <main class="reader" aria-label="Message">
  <div class="rtools">
   <button class="tb">{icon('reply')}<span>Reply</span></button><button class="tb">{icon('replyall')}<span>Reply all</span></button>
   <button class="tb ico" aria-label="Label">{icon('tag')}</button><button class="tb opt" aria-label="Move">{icon('move')}<span>Move</span></button>
   <button class="tb opt" aria-label="Trash">{icon('trash')}<span>Trash</span></button><button class="tb opt" aria-label="Mark">{icon('mark')}<span>Mark</span></button>
   <span class="sp"></span><button class="tb ico" aria-label="More">{icon('more')}</button>
  </div>
  <article class="msg">
   <h1 class="subject">Q2 Planning Update</h1>
   <div class="who"><span class="av big" style="--av:#3366a3">S</span>
    <div class="wtext"><p><b>Sarah Chen</b> <span class="addr">&lt;sarah.chen@acme.com&gt;</span></p><p class="rcpt">To: You &lt;you@acme.com&gt;</p><p class="rcpt">Cc: James Carter &lt;james.carter@acme.com&gt;</p></div>
    <div class="wmeta"><time>Today at 9:41 AM</time><button class="star on" aria-label="Starred">{icon('star','i')}</button></div></div>
   <div class="body">
    <p>Hi team,</p><p>Here's the latest update on our Q2 planning. The roadmap and timelines are now available in the shared drive.</p>
    <p>Please review the deck and share any feedback by end of day Friday.</p><p>Thanks,<br>Sarah</p>
    <div class="attach">{icon('file','i fi')}<span><b>Q2_Roadmap_Overview.pdf</b><small>PDF · 2.4 MB</small></span><button class="ib" aria-label="Download">{icon('down')}</button></div>
   </div>
  </article>
  <div class="replybar"><button class="split"><span>Reply</span>{icon('chev','i sm')}</button></div>
 </main>
 {myday_html}
</div></body></html>'''

BASE = '''
*{box-sizing:border-box;margin:0;padding:0}
html,body{overflow-x:clip;height:100%}
body{background:var(--canvas);color:var(--text);font:var(--fs-body)/1.45 var(--font-ui);-webkit-font-smoothing:antialiased}
button,a{font:inherit;color:inherit;background:none;border:0;text-decoration:none;cursor:pointer}
:focus-visible{outline:2px solid var(--focus);outline-offset:2px;transition:none}
.i{width:var(--icon);height:var(--icon);fill:none;stroke:currentColor;stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round;flex:none}
.i.sm{width:14px;height:14px}
.tnum,time{font-variant-numeric:tabular-nums}
.app{display:grid;grid-template-columns:var(--cols);height:100vh;gap:var(--gap);padding:var(--gap)}
.app>*{min-width:0;overflow:hidden;background:var(--pane);border-radius:var(--pane-r)}
.rail{display:flex;flex-direction:column;align-items:center;gap:6px;padding:12px 0;background:var(--rail)}
.rail .logo{color:var(--accent);margin-bottom:6px}
.rb{width:40px;height:40px;display:grid;place-items:center;border-radius:10px;color:var(--text-2)}
.rb:hover{background:var(--hover);color:var(--text)}
.rb.cur{background:var(--sel);color:var(--accent)}
.rb.gear{margin-top:auto}
.side{background:var(--side);padding:8px 10px;display:flex;flex-direction:column}
.phead{display:flex;align-items:center;justify-content:space-between;min-height:44px;padding:0 6px}
.phead h2{display:flex;align-items:center;gap:8px;font:600 var(--fs-title)/1.2 var(--font-head);letter-spacing:var(--track-title)}
.phead .acc{color:var(--accent)}
.hb{display:flex;gap:2px}
.ib{width:32px;height:32px;display:grid;place-items:center;border-radius:8px;color:var(--text-2)}
.ib:hover{background:var(--hover);color:var(--text)}
.sec{font:600 var(--fs-label)/1 var(--font-ui);color:var(--text-2);margin:18px 8px 6px}
.nav{display:flex;align-items:center;gap:10px;height:34px;padding:0 10px;border-radius:8px;color:var(--text)}
.nav .i{color:var(--text-2)}
.nav:hover{background:var(--hover)}
.nav.cur{background:var(--sel);color:var(--sel-fg)}
.nav.cur .i{color:var(--accent)}
.nav em{margin-left:auto;font-style:normal;font-size:12px;font-variant-numeric:tabular-nums;padding:1px 7px;border-radius:999px;background:var(--pill);color:var(--pill-fg)}
.nav span{flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.quota{margin-top:auto;padding:14px 8px 6px;border-top:1px solid var(--line)}
.quota b{display:block;font-weight:500}.quota small{color:var(--text-2);font-size:12px}
.bar{height:4px;border-radius:2px;background:var(--line);margin-top:8px}.bar span{display:block;width:4.2%;min-width:12%;height:100%;border-radius:2px;background:var(--accent)}
.list{display:flex;flex-direction:column;background:var(--list)}
.lhead{display:flex;align-items:baseline;justify-content:space-between;padding:14px 18px 2px}
.lhead h1{display:flex;align-items:center;gap:6px;font:700 var(--fs-large)/1.1 var(--font-head);letter-spacing:var(--track-large)}
.count{color:var(--text-2);font-size:13px}
.ltools{display:flex;align-items:center;gap:6px;padding:4px 12px 8px;border-bottom:1px solid var(--line)}
.ltools .ib:last-child{margin-left:auto}
.txt{display:flex;align-items:center;gap:4px;color:var(--text-2);font-size:13px;padding:6px 8px;border-radius:8px}
.txt:hover{background:var(--hover)}
.rows{list-style:none;overflow:hidden}
.row{display:grid;grid-template-columns:10px 36px minmax(0,1fr) 24px;gap:10px;align-items:start;padding:var(--row-pad);border-bottom:1px solid var(--row-line);position:relative}
.row:hover{background:var(--hover)}
.row.sel{background:var(--sel)}
.row.sel::before{content:"";position:absolute;left:0;top:8px;bottom:8px;width:3px;border-radius:2px;background:var(--accent);display:var(--sel-bar)}
.dot{width:8px;height:8px;border-radius:50%;margin-top:14px;background:transparent}
.row.unread .dot{background:var(--unread)}
.av{width:36px;height:36px;border-radius:50%;display:grid;place-items:center;color:#fff;font-weight:600;background:var(--av);font-size:15px}
.av.big{width:44px;height:44px;font-size:18px}
.rtext{min-width:0;display:flex;flex-direction:column;gap:1px}
.r1{display:flex;align-items:center;gap:6px}
.from{font-weight:500;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.row.unread .from{font-weight:700}
.r1 time{margin-left:auto;color:var(--text-2);font-size:12.5px;white-space:nowrap}
.row.unread .r1 time{color:var(--accent)}
.att{width:13px;height:13px;color:var(--text-2)}
.subj{font-size:var(--fs-small);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-weight:var(--subj-w)}
.prev{font-size:var(--fs-small);color:var(--text-2);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.star{width:24px;height:24px;display:grid;place-items:center;color:var(--text-3);margin-top:22px}
.star.on{color:var(--flag)}.star.on .i{fill:currentColor}
.reader{display:flex;flex-direction:column;background:var(--reader);container-type:inline-size}
@container (max-width:600px){.tb.opt span{display:none}.tb.opt{padding:0 8px}}
.rtools{display:flex;align-items:center;gap:2px;padding:8px 12px;border-bottom:1px solid var(--line);min-height:52px}
.tb{display:flex;align-items:center;gap:6px;height:34px;padding:0 9px;white-space:nowrap;flex:none;border-radius:8px;color:var(--text-2);font-size:13.5px}
.tb:hover{background:var(--hover);color:var(--text)}
.sp{flex:1}
.msg{flex:1;overflow:hidden;padding:24px 32px;max-width:var(--measure);width:100%;margin:var(--msg-margin)}
.subject{font:var(--subject-w) var(--fs-subject)/1.15 var(--font-subject);letter-spacing:var(--track-large);margin-bottom:18px;overflow-wrap:break-word;min-width:0}
.who{display:grid;grid-template-columns:44px minmax(0,1fr) auto;gap:14px;align-items:start;padding-bottom:18px;border-bottom:1px solid var(--line)}
.wtext p{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.addr,.rcpt{color:var(--text-2);font-size:13.5px}
.wmeta{display:flex;flex-direction:column;align-items:flex-end;gap:6px;color:var(--text-2);font-size:13px}
.wmeta .star{margin:0}
.body{padding-top:20px;font-size:var(--fs-read);line-height:1.6;max-width:62ch}
.body p{margin-bottom:14px}
.attach{display:flex;align-items:center;gap:14px;margin-top:22px;padding:14px 16px;border:1px solid var(--line);border-radius:12px;background:var(--raised);max-width:420px}
.attach span{flex:1;display:flex;flex-direction:column}.attach small{color:var(--text-2);font-size:12.5px}
.fi{width:28px;height:28px;color:var(--text-2)}
.replybar{padding:12px 32px 18px;margin:var(--msg-margin);max-width:var(--measure);width:100%}
.split{display:inline-flex;align-items:center;gap:10px;height:38px;padding:0 14px;border:1px solid var(--line-strong);border-radius:10px;background:var(--raised)}
.split:hover{background:var(--hover)}
.myday{background:var(--myday);padding:8px 14px;display:flex;flex-direction:column}
.events,.todos{list-style:none}
.events li{display:grid;grid-template-columns:76px 1fr;gap:10px;padding:8px 6px;border-radius:10px}
.events time{color:var(--text-2);font-size:13px}
.events b{display:block;font-weight:500}.events small{color:var(--text-2);font-size:12.5px}
.todos li{display:flex;align-items:center;gap:10px;padding:7px 6px;font-size:14px}
.cb{width:18px;height:18px;border-radius:50%;border:1.5px solid var(--line-strong);flex:none}
.cb.on{background:var(--accent);border-color:var(--accent);box-shadow:inset 0 0 0 3px var(--myday)}
.link{display:inline-flex;align-items:center;gap:6px;color:var(--link);font-size:13.5px;padding:6px;border-radius:8px;align-self:flex-start}
.link:hover{background:var(--hover)}
.focus{margin-top:6px;padding-top:4px;border-top:1px solid var(--line)}
.track{position:relative;height:4px;border-radius:2px;background:var(--line);margin:14px 8px 10px}
.track span{display:block;height:100%;border-radius:2px;background:var(--accent)}
.track i{position:absolute;top:50%;width:14px;height:14px;margin:-7px 0 0 -7px;border-radius:50%;background:var(--text)}
.frow{display:flex;justify-content:space-between;align-items:center;padding:0 2px;color:var(--text-2);font-size:13px}
.quote{margin-top:auto;padding:16px 8px 8px;border-top:1px solid var(--line)}
.quote p{font:var(--quote-font);color:var(--text)}
.quote p::before{content:"\\201C";color:var(--text-3);font-size:28px;line-height:0;vertical-align:-8px;margin-right:4px}
.quote cite{display:block;text-align:right;color:var(--text-2);font-style:normal;font-size:13px;margin-top:8px}
@media (prefers-reduced-motion:reduce){*{transition:none!important;animation:none!important}}
'''

DARK = """--canvas:#0c0c0e;--rail:#151517;--side:#1a1a1c;--list:#1c1c1e;--reader:#1c1c1e;--myday:#1a1a1c;--pane:#1c1c1e;
--raised:#262628;--hover:#2a2a2d;--sel:#1f3350;--sel-fg:#f2f2f7;--line:#2c2c2f;--line-strong:#3a3a3e;--row-line:#232326;
--text:#f2f2f7;--text-2:#a8a8b0;--text-3:#6e6e75;--accent:#4c9bff;--unread:#4c9bff;--flag:#ffb340;--link:#6aaeff;--focus:#4c9bff;
--pill:#2a3d5c;--pill-fg:#cfe0ff"""
LIGHT = """--canvas:#f2f2f7;--rail:#ebebf0;--side:#f2f2f7;--list:#ffffff;--reader:#ffffff;--myday:#f7f7fa;--pane:#ffffff;
--raised:#ffffff;--hover:#ececf1;--sel:#e1edff;--sel-fg:#0b1b33;--line:#e3e3e8;--line-strong:#cfcfd6;--row-line:#efeff3;
--text:#1d1d1f;--text-2:#5f5f66;--text-3:#a3a3ab;--accent:#0a66d8;--unread:#0a66d8;--flag:#c77700;--link:#0a5fc9;--focus:#0a66d8;
--pill:#e1edff;--pill-fg:#0b3a7a"""
TYPE = """--font-ui:"Adwaita Sans","Inter",system-ui,sans-serif;--font-head:"Adwaita Sans","Inter",system-ui,sans-serif;--font-subject:var(--font-head);
--fs-body:14px;--fs-small:13.5px;--fs-label:12px;--fs-title:17px;--fs-large:24px;--fs-subject:26px;--fs-read:15px;--icon:20px;
--track-title:-0.01em;--track-large:-0.02em;--subj-w:400;--subject-w:650;--quote-font:400 15px/1.45 var(--font-ui)"""

DESIGNS = [
 dict(n=1, title="Night Desk refined", cls="d1",
  tokens=DARK+";"+TYPE+";--cols:60px 236px 380px minmax(0,1fr) 288px;--gap:0px;--pane-r:0px;--row-pad:12px 14px 12px 10px;--measure:760px;--msg-margin:0;--sel-bar:block",
  css=".app>*+*{border-left:1px solid var(--line)}"),
 dict(n=2, title="Clear Day", cls="d2",
  tokens=LIGHT+";"+TYPE+";--fs-large:30px;--fs-subject:28px;--cols:60px 248px 400px minmax(0,1fr) 296px;--gap:0px;--pane-r:0px;--row-pad:12px 16px 12px 10px;--measure:780px;--msg-margin:0;--sel-bar:none",
  css=""".app>*+*{border-left:1px solid var(--line)}
.side .nav{background:transparent}.side{padding:8px 12px}
.side .sec{margin:18px 10px 6px}
.side .sec+.nav,.side .nav+.nav{border-radius:0}
.side .sec+.nav{border-radius:10px 10px 0 0}.side .nav:has(+ .sec),.side .nav:has(+ .quota){border-radius:0 0 10px 10px}
.side .nav{background:var(--raised);box-shadow:inset 0 -1px 0 var(--row-line)}
.side .nav.cur{background:var(--accent);color:#fff}.side .nav.cur .i{color:#fff}.side .nav.cur em{background:rgba(255,255,255,.25);color:#fff}
.row.sel{background:var(--accent)}.row.sel .from,.row.sel .subj,.row.sel time{color:#fff}.row.sel .prev{color:#dfe9ff}.row.sel .dot{background:#fff}
.events li{background:var(--raised);margin-bottom:6px;box-shadow:0 0 0 1px var(--line)}"""),
 dict(n=3, title="Quiet Focus", cls="d3", no_myday=True,
  side_extra='<h3 class="sec">Today</h3><a class="nav" href="#"><svg class="i" viewBox="0 0 24 24" aria-hidden="true"><rect x="3.5" y="5" width="17" height="15" rx="2"/><path d="M3.5 10h17"/></svg><span>Product Sync · 10:00</span></a><a class="nav" href="#"><svg class="i" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="7"/></svg><span>Review Q2 roadmap</span></a>',
  tokens=DARK.replace("#4c9bff","#8ab4f8").replace("#1f3350","#262b35")+";"+TYPE+";--fs-subject:30px;--fs-read:16px;--cols:60px 236px 400px minmax(0,1fr);--gap:0px;--pane-r:0px;--row-pad:14px 16px 14px 10px;--measure:720px;--msg-margin:0 auto;--sel-bar:block;--subject-w:600",
  css=".app>*+*{border-left:1px solid var(--line)}.rtools{justify-content:center}.rtools .sp{flex:0 0 40px}.av{filter:saturate(.6)}"),
 dict(n=4, title="Floating Panes", cls="d4",
  tokens=DARK.replace("--canvas:#0c0c0e","--canvas:#08080a").replace("--rail:#151517","--rail:transparent")+";"+TYPE+";--cols:56px 224px 368px minmax(0,1fr) 272px;--gap:8px;--pane-r:14px;--row-pad:10px 12px 10px 8px;--measure:760px;--msg-margin:0;--sel-bar:none",
  css=""".rail{background:transparent}.rows{padding:6px}.row{border-radius:12px;border-bottom:0;margin-bottom:2px}
.row.sel{background:var(--sel);box-shadow:inset 0 0 0 1px #2d4a74}.app>*{box-shadow:0 0 0 1px #202024}"""),
 dict(n=5, title="Paper", cls="d5",
  tokens="""--canvas:#f4f0e8;--rail:#ebe5da;--side:#f1ece2;--list:#faf7f1;--reader:#fffdf8;--myday:#f4efe6;--pane:#fffdf8;
--raised:#fffdf8;--hover:#ece5d8;--sel:#e7ddca;--sel-fg:#1f1a14;--line:#e2d9c8;--line-strong:#cbbfa9;--row-line:#ebe3d4;
--text:#1f1a14;--text-2:#6b6052;--text-3:#a89a85;--accent:#2f3b48;--unread:#b4532a;--flag:#b4532a;--link:#2f5a86;--focus:#2f3b48;
--pill:#e7ddca;--pill-fg:#3c3226;"""+TYPE.replace('--font-subject:var(--font-head)','--font-subject:"Noto Serif",Georgia,serif').replace('--quote-font:400 15px/1.45 var(--font-ui)','--quote-font:italic 400 17px/1.4 "Noto Serif",Georgia,serif')+";--fs-subject:34px;--fs-read:16px;--subject-w:500;--cols:60px 232px 396px minmax(0,1fr) 284px;--gap:0px;--pane-r:0px;--row-pad:14px 16px 14px 10px;--measure:720px;--msg-margin:0;--sel-bar:block",
  css=""".app>*+*{border-left:1px solid var(--line)}.lhead h1{font-family:"Noto Serif",Georgia,serif;font-weight:500;font-size:30px}
.subj{font-family:"Noto Serif",Georgia,serif;font-size:15px}.av{border-radius:8px}.av.big{border-radius:10px}
.phead h2{font-family:"Noto Serif",Georgia,serif;font-weight:500;font-size:20px}"""),
]

for d in DESIGNS:
    (OUT/f"design-{d['n']}.html").write_text(page(d))
print("wrote", len(DESIGNS))
