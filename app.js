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
