import * as THREE from 'three';

export const createHeroScene = (reducedMotionQuery: MediaQueryList, hero: HTMLElement) => {
  const bounds = hero.getBoundingClientRect();
  let heroVisible = bounds.bottom > 0 && bounds.top < window.innerHeight;
  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(60, window.innerWidth / window.innerHeight, 1, 2000);
  camera.position.set(0, 0, 800);

  const canvas = document.createElement('canvas');
  canvas.className = 'hero-canvas';
  canvas.setAttribute('aria-hidden', 'true');

  let renderer: THREE.WebGLRenderer;
  try {
    renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
  } catch {
    // The decorative scene must not prevent using the site when WebGL is unavailable.
    return;
  }
  let animationId: number | undefined;
  let img: HTMLImageElement | undefined;
  let disposed = false;
  const canRender = () => heroVisible && !document.hidden && !disposed;
  const cleanupTasks: Array<() => void> = [];
  const releaseRenderer = () => {
    try {
      renderer.dispose();
    } finally {
      try {
        renderer.forceContextLoss();
      } finally {
        canvas.remove();
      }
    }
  };
  const dispose = () => {
    if (disposed) return;
    disposed = true;
    if (animationId !== undefined) cancelAnimationFrame(animationId);
    if (img) {
      img.onload = null;
      img.onerror = null;
    }
    while (cleanupTasks.length > 0) {
      try {
        cleanupTasks.pop()?.();
      } catch {
        // Continue releasing the remaining scene resources.
      }
    }
    scene.clear();
    try {
      releaseRenderer();
    } catch {
      // Canvas removal and context loss are attempted by releaseRenderer even if disposal fails.
    }
  };

  try {
    document.body.prepend(canvas);
    renderer.setClearColor(0x09090b, 0);
    renderer.setSize(window.innerWidth, window.innerHeight);
    renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));

    // Circular particle texture
    const circleTexture = (() => {
      const size = 32;
      const cnv = document.createElement('canvas');
      cnv.width = size;
      cnv.height = size;
      const ctx = cnv.getContext('2d')!;
      const gradient = ctx.createRadialGradient(16, 16, 0, 16, 16, 16);
      gradient.addColorStop(0, 'rgba(250,250,250,1)');
      gradient.addColorStop(0.5, 'rgba(250,250,250,0.5)');
      gradient.addColorStop(1, 'rgba(250,250,250,0)');
      ctx.fillStyle = gradient;
      ctx.beginPath();
      ctx.arc(16, 16, 16, 0, Math.PI * 2);
      ctx.fill();
      return new THREE.CanvasTexture(cnv);
    })();
    cleanupTasks.push(() => circleTexture.dispose());

    // Sample logo pixels from image
    const logoTargets: THREE.Vector3[] = [];
    let particleCount = 0;
    let logoX = window.innerWidth > 768 ? 440 : 220;
    const logoY = 60;
    const logoScale = 0.34;
    let logoRightExtent = 0;
    let viewHeight = 2 * Math.tan(THREE.MathUtils.degToRad(camera.fov / 2)) * camera.position.z;
    let viewWidth = viewHeight * camera.aspect;
    const updateLogoPosition = () => {
      const preferredX = window.innerWidth > 768 ? 440 : 220;
      const nextX = Math.min(preferredX, viewWidth / 2 - logoRightExtent - 20);
      logoTargets.forEach((target) => { target.x += nextX - logoX; });
      logoX = nextX;
    };

    img = document.createElement('img');
    const logoImage = img;
    logoImage.crossOrigin = 'anonymous';
    logoImage.onerror = (e) => {
      console.error('[Intro] Image load failed', e);
    };
    logoImage.onload = () => {
      const tmpCanvas = document.createElement('canvas');
      const size = 1024;
      tmpCanvas.width = size;
      tmpCanvas.height = size;
      const ctx = tmpCanvas.getContext('2d')!;
      ctx.drawImage(logoImage, 0, 0, size, size);
      const imageData = ctx.getImageData(0, 0, size, size);
      const pixels = imageData.data;

      // Sample non-transparent pixels (stricter alpha check)
      const step = 6;
      for (let y = 0; y < size; y += step) {
        for (let x = 0; x < size; x += step) {
          const i = (y * size + x) * 4;
          const r = pixels[i];
          const g = pixels[i + 1];
          const b = pixels[i + 2];
          const alpha = pixels[i + 3];

          // Only sample fully opaque dark pixels (the actual icon, not anti-aliasing)
          if (alpha > 250 && r + g + b < 100) {
            const px = (x - size / 2) * logoScale;
            const py = (size / 2 - y) * logoScale;
            logoTargets.push(new THREE.Vector3(logoX + px, logoY + py, 0));
            logoRightExtent = Math.max(logoRightExtent, px);
          }
        }
      }

      particleCount = Math.min(logoTargets.length, 3000);
      updateLogoPosition();
      initParticles();
      updateScroll(window.scrollY, window.innerHeight);
      if (canRender()) renderFrame();
    };

    const geometry = new THREE.BufferGeometry();
    cleanupTasks.push(() => geometry.dispose());
    const material = new THREE.PointsMaterial({
      color: 0xfafafa,
      size: 2.5,
      transparent: true,
      opacity: 0.9,
      map: circleTexture,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    });
    cleanupTasks.push(() => material.dispose());

    let particles: THREE.Points | null = null;
    const originals: THREE.Vector3[] = [];
    let progress = 0;
    let pointerX = 0;
    let pointerY = 0;
    const pointerQuery = window.matchMedia('(hover: hover) and (pointer: fine)');
    const resetPointer = () => {
      pointerX = 0;
      pointerY = 0;
      camera.position.x = 0;
      camera.position.y = 0;
    };
    const ambientCount = 520;
    const ambientGeometry = new THREE.BufferGeometry();
    cleanupTasks.push(() => ambientGeometry.dispose());
    const ambientMaterial = new THREE.PointsMaterial({
      size: 3.6,
      sizeAttenuation: false,
      transparent: true,
      map: circleTexture,
      depthWrite: false,
    });
    cleanupTasks.push(() => ambientMaterial.dispose());
    const ambientSeeds = Array.from({ length: ambientCount }, () =>
      new THREE.Vector3(Math.random(), Math.random(), (Math.random() - 0.5) * 240),
    );
    ambientGeometry.setAttribute('position', new THREE.BufferAttribute(new Float32Array(ambientCount * 3), 3));
    scene.add(new THREE.Points(ambientGeometry, ambientMaterial));

    const initParticles = () => {
      const positions = new Float32Array(particleCount * 3);

      for (let i = 0; i < particleCount; i++) {
        const i3 = i * 3;
        const x = (Math.random() - 0.5) * 2000;
        const y = (Math.random() - 0.5) * 1000;
        const z = (Math.random() - 0.5) * 400;
        positions[i3] = x;
        positions[i3 + 1] = y;
        positions[i3 + 2] = z;
        originals.push(new THREE.Vector3(x, y, z));
      }

      geometry.setAttribute('position', new THREE.BufferAttribute(positions, 3));
      particles = new THREE.Points(geometry, material);
      scene.add(particles);
    };

    const updateScroll = (scrollY: number, windowHeight: number) => {
      const scrollProgress = Math.min(scrollY / windowHeight, 1);
      material.opacity = 0.9 * (1 - scrollProgress);
      const wasVisible = particles?.visible;
      if (particles) {
        particles.visible = material.opacity > 0;
        if (particles.visible) particles.position.y = scrollY * viewHeight / windowHeight;
      }
      if (reducedMotionQuery.matches && canRender()) {
        if (particles?.visible && !wasVisible) renderFrame();
        else renderer.render(scene, camera);
      }
    };

    const timer = new THREE.Timer();
    let elapsed = 0;

    const renderFrame = () => {
      const reducedMotion = reducedMotionQuery.matches;
      timer.update();
      const delta = reducedMotion ? 0 : Math.min(timer.getDelta(), 0.05);
      elapsed += delta;
      camera.position.x += (pointerX - camera.position.x) * 0.08;
      camera.position.y += (pointerY - camera.position.y) * 0.08;
      if (particles?.visible) {
        progress = reducedMotion ? 1 : Math.min(progress + delta * 0.72, 1);
        const eased = 1 - Math.pow(1 - progress, 3);
        const positions = geometry.attributes.position.array as Float32Array;
        for (let i = 0; i < particleCount; i++) {
          const i3 = i * 3;
          const orig = originals[i];
          const tgt = logoTargets[i];
          positions[i3] = THREE.MathUtils.lerp(orig.x, tgt.x, eased);
          positions[i3 + 1] = THREE.MathUtils.lerp(orig.y, tgt.y, eased);
          positions[i3 + 2] = THREE.MathUtils.lerp(orig.z, tgt.z, eased);
          if (!reducedMotion && progress > 0.85) {
            positions[i3] += Math.sin(elapsed * 0.4 + i * 0.1) * 0.4;
            positions[i3 + 1] += Math.cos(elapsed * 0.25 + i * 0.15) * 0.4;
          }
        }
        geometry.attributes.position.needsUpdate = true;
      }

      const positions = ambientGeometry.attributes.position.array as Float32Array;
      for (let i = 0; i < ambientCount; i++) {
        const i3 = i * 3;
        const seed = ambientSeeds[i];
        const depthScale = (camera.position.z - seed.z) / camera.position.z;
        const width = viewWidth * depthScale + 64;
        const height = viewHeight * depthScale + 64;
        positions[i3] = ((seed.x + elapsed * (0.004 + i % 5 * 0.0008)) % 1 - 0.5) * width
          + Math.sin(elapsed * 0.45 + i) * 10;
        positions[i3 + 1] = ((seed.y + elapsed * (0.012 + i % 7 * 0.0015)) % 1 - 0.5) * height;
        positions[i3 + 2] = seed.z;
      }
      ambientGeometry.attributes.position.needsUpdate = true;
      renderer.render(scene, camera);
    };

    const animate = () => {
      animationId = undefined;
      if (!canRender()) return;
      renderFrame();
      if (!reducedMotionQuery.matches) animationId = requestAnimationFrame(animate);
    };
    const updateMotion = () => {
      if (animationId !== undefined) cancelAnimationFrame(animationId);
      timer.reset();
      resetPointer();
      animate();
    };
    const handlePointerMove = (event: PointerEvent) => {
      if (event.pointerType === 'touch' || !pointerQuery.matches || reducedMotionQuery.matches) return;
      pointerX = (event.clientX / window.innerWidth - 0.5) * 24;
      pointerY = (0.5 - event.clientY / window.innerHeight) * 16;
    };
    const visibilityObserver = new IntersectionObserver((entries) => {
      heroVisible = entries[entries.length - 1].isIntersecting;
      updateMotion();
    });
    const updateTheme = () => {
      const styles = getComputedStyle(document.documentElement);
      const color = styles.getPropertyValue('--particle-color').trim();
      const blending = document.documentElement.dataset.theme === 'light'
        ? THREE.NormalBlending : THREE.AdditiveBlending;
      [material, ambientMaterial].forEach((pointsMaterial) => {
        pointsMaterial.color.set(color);
        pointsMaterial.blending = blending;
      });
      ambientMaterial.opacity = Number(styles.getPropertyValue('--particle-opacity'));
      if (canRender()) renderer.render(scene, camera);
    };

    const handleResize = () => {
      camera.aspect = window.innerWidth / window.innerHeight;
      camera.updateProjectionMatrix();
      renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
      renderer.setSize(window.innerWidth, window.innerHeight);
      viewHeight = 2 * Math.tan(THREE.MathUtils.degToRad(camera.fov / 2)) * camera.position.z;
      viewWidth = viewHeight * camera.aspect;
      updateLogoPosition();
      updateScroll(window.scrollY, window.innerHeight);
      if (canRender()) renderFrame();
    };
    window.addEventListener('resize', handleResize);
    cleanupTasks.push(() => window.removeEventListener('resize', handleResize));
    hero.addEventListener('pointermove', handlePointerMove, { passive: true });
    cleanupTasks.push(() => hero.removeEventListener('pointermove', handlePointerMove));
    hero.addEventListener('pointerleave', resetPointer);
    cleanupTasks.push(() => hero.removeEventListener('pointerleave', resetPointer));
    pointerQuery.addEventListener('change', resetPointer);
    cleanupTasks.push(() => pointerQuery.removeEventListener('change', resetPointer));
    visibilityObserver.observe(hero);
    cleanupTasks.push(() => visibilityObserver.disconnect());
    window.addEventListener('site-theme-change', updateTheme);
    cleanupTasks.push(() => window.removeEventListener('site-theme-change', updateTheme));
    document.addEventListener('visibilitychange', updateMotion);
    cleanupTasks.push(() => document.removeEventListener('visibilitychange', updateMotion));
    reducedMotionQuery.addEventListener('change', updateMotion);
    cleanupTasks.push(() => reducedMotionQuery.removeEventListener('change', updateMotion));

    updateTheme();
    updateScroll(window.scrollY, window.innerHeight);
    updateMotion();
    logoImage.src = './assets/zisla-icon.png';
    return {
      dispose,
      updateScroll,
    };
  } catch (error) {
    dispose();
    throw error;
  }
};
