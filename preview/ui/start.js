const live=new LiveView.LiveSocket('/live',Phoenix.Socket,{params:{_csrf_token:document.querySelector('meta[name=csrf-token]').content}});
live.connect();
document.addEventListener('click',e=>{let x=e.target.closest('[data-confirm]');if(x&&!confirm(x.dataset.confirm)){e.preventDefault();e.stopImmediatePropagation()}},true);
