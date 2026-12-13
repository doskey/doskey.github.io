// One WebGL context follows the visible shot. All navigation, original images,
// captions and links are usable before this module loads or if the GPU is lost.
const get = s => document.querySelector(s);
const root = document.documentElement;
const hero = get('.landscape');
const viewer = get('#viewer');
const projection = get('.projection');
const toggle = get('#lighting');
const reel = get('#reel');
const playback = get('#playback');
const burst = get('#burst');
const smallMotion = matchMedia('(prefers-reduced-motion: reduce)');
const posters = [...document.querySelectorAll('.gallery figure a')];
const canvas = document.createElement('canvas');
canvas.className = 'rays';
canvas.setAttribute('aria-hidden', 'true');

let renderer, pending, enabled = false, available = true;
let heroIndex = Number(get('.scene-number').textContent) - 1;
let scene, anchor, bounds, sizeDirty = true;
let epoch = 0, running = 0, lastTime = 0, elapsed = 0, eventAt = -100;
let slow = 0, quality = 1, paused = false, galleryFocus = null;
const visible = new Set();
const aim = [0,0];
const gaze = [0,0];
const isFilm = () => viewer.open && viewer.classList.contains('film');
const inChinese = () => root.lang === 'zh-CN';
const autoAllowed = () => !smallMotion.matches && !navigator.connection?.saveData;

function labels() {
    const zh = inChinese();
    toggle.title = zh ? '场景光追与动画' : 'Ray-traced scenes';
    reel.title = zh ? '播放四幕场景' : 'Play the four scenes';
    burst.title = zh ? '绽放烟花' : 'Launch fireworks';
    playback.title = paused ? (zh ? '继续放映' : 'Resume film') : (zh ? '暂停放映' : 'Pause film');
    playback.setAttribute('aria-label', playback.title);
    playback.querySelector('use').setAttribute('href', paused ? '#i-play' : '#i-pause');
}
function controls() {
    toggle.hidden = !available;
    toggle.setAttribute('aria-pressed',String(enabled));
    reel.hidden = !enabled || !viewer.showModal;
    playback.hidden = !enabled || !isFilm();
    burst.hidden = !enabled || !viewer.open;
    root.classList.toggle('lit',enabled);
    labels();
}
function stop() {
    cancelAnimationFrame(running);
    running = lastTime = 0;
}
function detach() {
    stop();
    anchor?.classList.remove('projecting');
    canvas.remove();
    anchor = scene = null;
}
function fallback(error) {
    if (error) console.warn('Scene rendering unavailable:',error);
    epoch++;
    available = enabled = false;
    detach();
    controls();
}
async function enable(on) {
    enabled = false;
    detach();
    ++epoch;
    controls();
    if (!on || !available) return;
    const token = epoch;
    try {
        pending ??= import('./renderer.js').then(m => m.createRenderer(canvas));
        renderer = await pending;
        if (epoch !== token) return;
        if (!renderer) return fallback();
        enabled = true;
        controls();
        select();
    } catch (err) {
        fallback(err);
    }
}

// Match object-fit and object-position, accounting for the portrait grid's
// clipped left edge. Never allocate a framebuffer for invisible overscan.
function layout() {
    const img = scene.image;
    const rect = img.getBoundingClientRect();
    const container = anchor.getBoundingClientRect();
    const css = getComputedStyle(img);
    const fit = css.objectFit === 'contain' ? Math.min : Math.max;
    const scale = fit(rect.width/1672,rect.height/941);
    if (!scale) return null;
    const [px,py] = css.objectPosition.split(' ').map(x => parseFloat(x)/100);
    const left = rect.left - container.left + (rect.width - 1672*scale)*px;
    const top = rect.top - container.top + (rect.height - 941*scale)*py;
    const x = Math.max(0,rect.left-container.left,left);
    const y = Math.max(0,rect.top-container.top,top);
    const w = Math.min(container.width,rect.right-container.left,left+1672*scale)-x;
    const h = Math.min(container.height,rect.bottom-container.top,top+941*scale)-y;
    if (w<=0 || h<=0) return null;
    const budget = matchMedia('(pointer:coarse)').matches ? 1050000 : 2100000;
    const ratio = Math.min(devicePixelRatio,2,Math.sqrt(budget/(w*h))) * quality;
    Object.assign(canvas.style, {
        left:x+'px', top:y+'px', width:w+'px', height:h+'px',
        maskImage:css.maskImage, maskComposite:css.maskComposite
    });
    return {
        index:scene.index, image:img,
        width:Math.max(1, Math.round(w*ratio)), height:Math.max(1, Math.round(h*ratio)),
        crop:[(x-left)/scale,(y-top)/scale,w/scale,h/scale]
    };
}

function queue() {
    if (enabled && anchor && !document.hidden && !running) running = requestAnimationFrame(frame);
}
function resize() {
    sizeDirty = true;
    queue();
}
function frame(now) {
    running = 0;
    const dt = lastTime ? (now-lastTime)/1000 : 0;
    const film = isFilm();
    const interval = film ? 1/48 : 1/30;
    if (dt && dt<interval-.001) return queue();
    lastTime = now;
    if (!paused) elapsed += Math.min(dt,.08);
    if (!paused && elapsed>1. && dt>.061 && quality>.56) {
        if (++slow>=9) {
            quality = Math.max(.56, quality*.8);
            slow = 0;
            sizeDirty = true;
        }
    } else slow = Math.max(0,slow-1);
    if (sizeDirty) {
        bounds = layout();
        sizeDirty = false;
    }
    if (!bounds) return;
    if (film && elapsed>=8.5) {
        viewer.querySelector('[data-step="1"]').click();
        return;
    }
    const progress = Math.min(elapsed/8.5,1);
    const move = .5-.5*Math.cos(Math.PI*progress);
    const glide = film ? .4*(2*move-1) : 0;
    for(let i=0;i<2;i++) gaze[i]+=(aim[i]-gaze[i])*(1-Math.exp(-dt*4.));
    const cue = elapsed-eventAt;
    try {
        renderer.draw({
            ...bounds, time:elapsed+.38, cue:cue<6.3 ? cue : -1,
            look:[gaze[0]+glide, gaze[1]], dolly:film ? .65+3.15*move : .24
        });
    } catch(err) {
        fallback(err);
        return;
    }
    if (!canvas.isConnected) {
        anchor.append(canvas);
        anchor.classList.add('projecting');
    }
    if (film) {
        projection.style.setProperty('--progress',(progress*100)+'%');
        canvas.style.opacity = String(Math.min(1,elapsed/.54,(8.5-elapsed)/.56));
    } else canvas.style.removeProperty('opacity');
    if (!paused) queue();
}

// Keep the other gallery tiles lit without running three additional WebGL
// contexts. Only the focused tile moves. The stills use the same ray tracer.
function galleryStills() {
    for (const [i, tile] of posters.entries()) {
        const image = tile.querySelector('img');
        if (!image.naturalWidth || tile.querySelector('.still')) continue;
        const still = document.createElement('canvas');
        still.width = 1008;
        still.height = 567;
        still.className = 'still';
        still.setAttribute('aria-hidden','true');
        const ctx = still.getContext('2d', { alpha:false });
        if (!ctx) continue;
        renderer.draw({
            image, index:i+1, width:still.width, height:still.height,
            crop:[0,0,1672,941], look:[0,0], time:[4.5,2.56,1.1][i], dolly:0, cue:-1
        });
        ctx.drawImage(canvas,0,0);
        tile.append(still);
    }
}

async function select() {
    if (!enabled) return;
    const inView = posters.find(a=>visible.has(a) && a===galleryFocus) || posters.find(a=>visible.has(a));
    const host = viewer.open ? projection : visible.has(hero) ? hero : inView;
    const index = viewer.open ? Number(viewer.dataset.shot) : host===hero ? heroIndex : posters.indexOf(host)+1;
    if(host && host===anchor && scene?.index===index) return;
    const token = ++epoch;
    const sameScreen = host===projection && anchor===projection;
    detach();
    if(!sameScreen) paused = false;
    controls();
    if (!host) return;
    const image = host.querySelector(host===hero ? 'img.active' : 'img');
    try {
        await image.decode();
    } catch {
        if (!image.naturalWidth && epoch===token) {
            if (isFilm()) viewer.close();
            return;
        }
    }
    if (epoch!==token || !enabled) return;
    if (posters.includes(host)) {
        try { galleryStills(); } catch (error) { return fallback(error); }
    }
    anchor = host;
    scene = { image, index };
    eventAt = -100;
    elapsed = slow = 0;
    gaze.fill(0);
    aim.fill(0);
    sizeDirty = true;
    if (host===projection && !isFilm()) paused=false;
    if (paused) elapsed = .6;
    queue();
}

function launch() {
    if (!enabled || !anchor || elapsed-eventAt<.65) return;
    eventAt = elapsed;
    paused = false;
    labels();
    queue();
}
function pause() {
    paused = !paused;
    labels();
    if (paused) stop();
    else queue();
}

function start() {
    const visibility = new IntersectionObserver(entries => {
        for (const entry of entries) {
            if(entry.isIntersecting) visible.add(entry.target);
            else visible.delete(entry.target);
        }
        select();
    });
    const dimensions = new ResizeObserver(resize);
    for(const node of [hero,projection,...posters]) {
        dimensions.observe(node);
        if(node!==projection)visibility.observe(node);
    }
    for(const a of posters) {
        for(const event of ['pointerenter','focus']) a.addEventListener(event,()=>{
            galleryFocus = a;
            select();
        });
    }
    window.addEventListener('resize',resize);
    window.addEventListener('pointermove',e=>{
        if (!enabled || paused || e.pointerType==='touch') return;
        aim[0]=2*e.clientX/innerWidth-1;
        aim[1]=1-2*e.clientY/innerHeight;
    },{passive:true});
    document.addEventListener('visibilitychange',()=>{
        if(document.hidden) stop();
        else queue();
    });
    hero.addEventListener('scenechange',e=>{
        heroIndex = e.detail;
        select();
    });
    new MutationObserver(select).observe(viewer,{attributes:true,attributeFilter:['open','data-shot']});
    new MutationObserver(labels).observe(root,{attributes:true,attributeFilter:['lang']});
    playback.addEventListener('click',pause);
    burst.addEventListener('click',launch);
    projection.addEventListener('click',launch);
    toggle.addEventListener('click',()=>{
        try {localStorage.setItem('doskey-lighting',enabled?'off':'on');} catch {}
        enable(!enabled);
    });
    canvas.addEventListener('webglcontextlost',event=>{
        event.preventDefault();
        renderer = pending = null;
        fallback();
    });
    canvas.addEventListener('webglcontextrestored',()=>{
        available=true;
        autoStart();
    });
    function autoStart(){
        let manualOff = false;
        try { manualOff=localStorage.getItem('doskey-lighting')==='off'; } catch {}
        enable(autoAllowed() && !manualOff);
    }
    smallMotion.addEventListener('change',autoStart);
    autoStart();
}
if (window.WebGL2RenderingContext && window.ResizeObserver && window.IntersectionObserver) {
    start();
}
