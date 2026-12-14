const demo = document.querySelector('.demo');
const toggle = document.querySelector('[role="switch"]');
toggle.addEventListener('click', () => {
  const enabled = toggle.getAttribute('aria-checked') !== 'true';
  toggle.setAttribute('aria-checked',String(enabled));
  demo.classList.toggle('off',!enabled);
  document.querySelector('#state').textContent = enabled ? toggle.dataset.on : toggle.dataset.off;
});
const languages=document.querySelector('.languages');
document.addEventListener('click',e=>{if(!languages.contains(e.target))languages.open=false});
document.addEventListener('keydown',e=>{if(e.key==='Escape' && languages.open){languages.open=false;languages.querySelector('summary').focus()}});

// All changes are temporary and confined to this demo.
const dock = demo.querySelector('.dock');
const tiles = Array.from(dock.querySelectorAll('button.tile'));
const restore = document.querySelector('#restore');
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
let drag = null;

function updateDock(change) {
  const before = new Map(Array.from(dock.children, el => [el, el.getBoundingClientRect()]));
  change();
  restore.hidden = !tiles.some(tile => tile.hidden);
  if (reduced.matches) return;
  for (const [tile, rect] of before) {
    if (!tile.offsetWidth) continue;
    const x = rect.left - tile.getBoundingClientRect().left;
    tile.animate([rect.width ? {transform:'translateX('+x+'px)'} : {opacity:0,transform:'scale(.55)'},
                  {opacity:1,transform:'none'}], {duration:210,easing:'cubic-bezier(.2,.75,.25,1)'});
  }
}

function removeTile(tile, keyboard = false) {
  if (!tiles.includes(tile)) return;
  updateDock(() => { tile.hidden = true; });
  if (keyboard) restore.focus({preventScroll:true});
}

restore.addEventListener('click', () => {
  const focusToggle = restore.matches(':focus-visible');
  if (drag) cancel();
  updateDock(() => tiles.forEach(tile => { tile.hidden = false; }));
  if (focusToggle) toggle.focus({preventScroll:true});
});

function move(event) {
  if (!drag || event.pointerId !== drag.id) return;
  const dx = event.clientX - drag.startX;
  const dy = event.clientY - drag.startY;
  if (!drag.ghost) {
    if (Math.hypot(dx,dy) < 5) return;
    const ghost = document.createElement('div');
    ghost.className = 'drag-preview';
    ghost.setAttribute('aria-hidden','true');
    ghost.dataset.label = document.documentElement.lang.startsWith('zh') ? '移除' : 'Remove';
    ghost.style.width = drag.rect.width + 'px';
    ghost.append(drag.tile.firstElementChild.cloneNode());
    document.body.append(ghost);
    drag.ghost = ghost;
    drag.tile.classList.add('dragging');
    document.body.classList.add('drag-active');
  }
  const {left,top,right,bottom} = drag.bounds;
  // Finder and Trash follow the pointer but never offer removal.
  const outside = event.clientX < left || event.clientX > right || event.clientY < top || event.clientY > bottom;
  drag.away = outside && tiles.includes(drag.tile);
  drag.ghost.classList.toggle('remove',drag.away);
  drag.ghost.style.transform = 'translate3d('+(drag.rect.left+dx)+'px,'+(drag.rect.top+dy)+'px,0) scale(1.12)';
}

function finish(commit) {
  if (!drag) return;
  const {tile,ghost,away,id} = drag;
  drag = null;
  if (tile.hasPointerCapture(id)) tile.releasePointerCapture(id);
  document.body.classList.remove('drag-active');
  if (!ghost) return;
  ghost.remove();
  tile.classList.remove('dragging');
  if (commit && away) {
    removeTile(tile);
    if (reduced.matches) return;
    ghost.classList.remove('remove');
    document.body.append(ghost);
    const start = ghost.style.transform;
    const puff = ghost.animate([{opacity:1,transform:start},{opacity:0,transform:start+' scale(.28)'}],
                               {duration:160,easing:'ease-out'});
    puff.onfinish = puff.oncancel = () => ghost.remove();
  } else if (!reduced.matches) {
    const {left,top} = tile.getBoundingClientRect();
    const pos = new DOMMatrix(ghost.style.transform);
    tile.firstElementChild.animate([{transform:'translate('+(pos.m41-left)+'px,'+(pos.m42-top)+'px) scale(1.12)'},
                  {transform:'none'}],{duration:260,easing:'cubic-bezier(.2,.83,.32,1.06)'});
  }
}
function cancel() { finish(false); }

dock.addEventListener('pointerdown', e => {
  const tile = e.target.closest('.tile');
  if (!tile || drag || !e.isPrimary || e.button !== 0) return;
  tile.firstElementChild.getAnimations().forEach(animation => animation.cancel());
  tile.setPointerCapture(e.pointerId);
  drag = {tile,id:e.pointerId,startX:e.clientX,startY:e.clientY,
          rect:tile.getBoundingClientRect(),bounds:dock.getBoundingClientRect()};
});
dock.addEventListener('pointermove',move);
dock.addEventListener('pointerup', e => {
  if (drag && e.pointerId === drag.id) { move(e); finish(true); }
});
for (const name of ['pointercancel','lostpointercapture']) {
  dock.addEventListener(name,e => { if (drag && e.pointerId === drag.id) cancel(); });
}
window.addEventListener('blur', cancel);
window.addEventListener('resize', cancel);
window.addEventListener('keydown', e => { if (e.key === 'Escape') cancel(); });
dock.addEventListener('keydown', e => {
  if (e.target.matches('button.tile') && ['Delete','Backspace'].includes(e.key)) {
    e.preventDefault();
    cancel();
    removeTile(e.target,true);
  }
});
dock.addEventListener('click', e => {
  const tile = e.target.closest('button.tile');
  if (tile && e.detail === 0 && !drag) removeTile(tile,true);
});
