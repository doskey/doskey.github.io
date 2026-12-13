(() => {
    const root = document.documentElement;
    const find = selector => document.querySelector(selector);
    const all = selector => [...document.querySelectorAll(selector)];
    const setIcon = (button, icon) => button.querySelector('use').setAttribute('href', '#i-' + icon);
    const isChinese = () => root.lang === 'zh-CN';

    const text = all('[data-zh]').map(el => [el, el.textContent]);
    const labels = all('[data-zh-label]').map(el => [el, el.getAttribute('aria-label')]);
    const images = all('[data-zh-alt]').map(el => [el, el.alt]);
    const title = document.title;
    function setLanguage(zh) {
        root.lang = zh ? 'zh-CN' : 'en';
        for (const [el, en] of text) el.textContent = zh ? el.dataset.zh : en;
        document.title = zh ? '李丁盼 Doskey Lee — ' + find('.roles').textContent : title;
        for (const [el, en] of labels) el.setAttribute('aria-label', zh ? el.dataset.zhLabel : en);
        for (const [el, en] of images) el.alt = zh ? el.dataset.zhAlt : en;
        updateSound();
    }

    const sound = find('#sound');
    const music = find('#music');
    music.volume = 0.42;
    function updateSound() {
        const paused = music.paused;
        const title = paused ? ['Play music', '播放音乐'] : ['Pause music', '暂停音乐'];
        sound.title = title[isChinese() ? 1 : 0];
        sound.setAttribute('aria-pressed', String(!paused));
        setIcon(sound, paused ? 'volume-x' : 'volume-2');
    }
    sound.addEventListener('click', async () => {
        if (!music.paused) return music.pause();
        try {
            await music.play();
        } catch (error) {
            if (error.name !== 'AbortError') {
                sound.title = isChinese() ? '暂时无法播放音乐' : 'Music is unavailable';
            }
        }
    });
    music.addEventListener('playing', updateSound);
    music.addEventListener('pause', updateSound);
    document.addEventListener('visibilitychange', () => {
        if (document.hidden) music.pause();
    });
    updateSound();

    try {
        if (localStorage.getItem('doskey-lang') === 'zh-CN') setLanguage(true);
    } catch { /* Storage is optional for local previews. */ }
    find('#language').addEventListener('click', () => {
        setLanguage(!isChinese());
        try { localStorage.setItem('doskey-lang', root.lang); } catch {}
    });

    const menu = find('#menu');
    const header = find('.masthead');
    function showMenu(open) {
        header.classList.toggle('open', open);
        menu.setAttribute('aria-expanded', String(open));
        setIcon(menu, open ? 'close' : 'menu');
    }
    menu.addEventListener('click', event => {
        const open = !header.classList.contains('open');
        showMenu(open);
        if (open && event.detail === 0) find('#navigation a').focus();
    });
    document.addEventListener('click', event => {
        if (header.classList.contains('open') && !menu.contains(event.target)) showMenu(false);
    });
    document.addEventListener('keydown', event => {
        if (event.key === 'Escape' && header.classList.contains('open')) {
            showMenu(false);
            menu.focus();
        }
    });
    document.addEventListener('focusin', event => {
        if (header.classList.contains('open') && !header.contains(event.target)) showMenu(false);
    });
    find('.tools').hidden = false;

    // The studio opens the page. The three scenes that follow are also the hobby gallery.
    const figures = all('.gallery figure');
    const scenes = [find('.scene')];
    const sceneUrls = [scenes[0].src, ...figures.map(figure => figure.querySelector('a').href)];
    const captions = all('.scene-label [data-zh]');
    let selected = 0;
    const wrap = (i, length) => (i + length) % length;
    async function changeScene(amount) {
        selected = wrap(selected + amount, sceneUrls.length);
        const target = scenes[selected] ??= new Image();
        if (!target.src) {
            target.src = sceneUrls[selected];
            target.className = 'scene';
            target.alt = '';
            scenes[0].after(target);
        }
        try {
            await target.decode();
        } catch {
            if (!target.naturalWidth) return;
        }
        if (target !== scenes[selected]) return;
        scenes.forEach(img => img.classList.toggle('active', img === target));
        captions.forEach((caption, i) => caption.hidden = i !== selected);
        find('.scene-number').textContent = String(selected + 1).padStart(2, '0');
        find('.landscape').dispatchEvent(new CustomEvent('scenechange', { detail: selected }));
    }
    function carousel(container, move) {
        container.querySelectorAll('[data-step]').forEach(button => {
            button.addEventListener('click', () => move(Number(button.dataset.step)));
        });
        container.addEventListener('keydown', event => {
            if (event.key === 'ArrowLeft') move(-1);
            if (event.key === 'ArrowRight') move(1);
        });
        let start;
        container.addEventListener('touchstart', event => {
            start = event.touches.length === 1 ? event.touches[0] : null;
        }, { passive: true });
        container.addEventListener('touchend', event => {
            if (!start) return;
            const end = event.changedTouches[0];
            const dx = end.clientX - start.clientX;
            const dy = end.clientY - start.clientY;
            if (Math.abs(dx) > Math.max(60, 2 * Math.abs(dy))) move(dx > 0 ? -1 : 1);
            start = null;
        }, { passive: true });
    }
    carousel(find('.hero'), changeScene);
    find('.scene-picker').hidden = false;

    const waves = all('#waves details');
    const expand = find('#expand');
    const allOpen = () => waves.every(wave => wave.open);
    function updateExpand() {
        const open = allOpen();
        setIcon(expand, open ? 'minus' : 'plus');
        const [more, less] = expand.querySelectorAll('span');
        more.hidden = open;
        less.hidden = !open;
    }
    waves.forEach(wave => wave.addEventListener('toggle', updateExpand));
    expand.addEventListener('click', () => {
        const state = !allOpen();
        waves.forEach(wave => wave.open = state);
    });
    updateExpand();
    expand.hidden = false;

    const viewer = find('#viewer');
    let current = 0;
    function showImage(index) {
        const film = viewer.classList.contains('film');
        current = wrap(index, film ? sceneUrls.length + 1 : figures.length);
        const shot = film ? current - 1 : current + 1;
        const figure = figures[shot - 1];
        const image = viewer.querySelector('img');
        const caption = shot < 0 ? 'doskey.net' : captions[shot].textContent;
        image.src = sceneUrls[Math.max(0, shot)];
        image.alt = figure ? figure.querySelector('img').alt : caption;
        viewer.querySelector('.viewer-bar span').textContent = film ? caption : figure.querySelector('h3').textContent;
        viewer.dataset.shot = shot;
    }
    if (viewer.showModal) {
        find('#reel').addEventListener('click', () => {
            viewer.classList.add('film');
            showImage(0);
            viewer.showModal();
        });
        viewer.addEventListener('close', () => viewer.classList.remove('film'));
        figures.forEach((figure, i) => {
            figure.querySelector('a').addEventListener('click', event => {
                if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
                event.preventDefault();
                viewer.classList.remove('film');
                showImage(i);
                viewer.showModal();
            });
        });
        carousel(viewer, step => showImage(current + step));
        find('#close').addEventListener('click', () => viewer.close());
        viewer.addEventListener('click', event => {
            if (event.target === viewer) viewer.close();
        });
    }

    const emailToggle = find('#email-toggle');
    const email = find('#email');
    const mailLink = email.querySelector('a');
    function showEmail(open) {
        if (open) {
            // Keep the address out of the initial page. Encoding only deters simple scrapers.
            const address = atob('ZG9za2V5LmxlZUBnbWFpbC5jb20=');
            mailLink.textContent = address;
            mailLink.href = 'mailto:' + address;
        } else {
            mailLink.removeAttribute('href');
            mailLink.textContent = '';
        }
        email.hidden = !open;
        emailToggle.setAttribute('aria-expanded', String(open));
        setIcon(emailToggle, open ? 'minus' : 'plus');
    }
    emailToggle.hidden = false;
    emailToggle.addEventListener('click', () => showEmail(email.hidden));
    find('#contact').addEventListener('keydown', event => {
        if (event.key === 'Escape' && !email.hidden) {
            showEmail(false);
            emailToggle.focus();
        }
    });

    const copy = find('#copy');
    if (navigator.clipboard?.writeText) {
        const message = email.querySelector('[role=status]');
        let timeout;
        copy.hidden = false;
        copy.addEventListener('click', async () => {
            try {
                await navigator.clipboard.writeText(mailLink.textContent);
                message.textContent = isChinese() ? '已复制邮箱地址' : 'Email copied';
                setIcon(copy, 'check');
            } catch {
                message.textContent = isChinese() ? '请手动选择并复制邮箱地址' : 'Select the email address to copy it manually.';
            }
            clearTimeout(timeout);
            timeout = setTimeout(() => {
                setIcon(copy, 'copy');
                message.textContent = '';
            }, 2500);
        });
    }
})();
