// Only the road sparks and the brief scene change respond to motion.
// Stop painting whenever the player leaves the hero or opens a dialog.
export function roadSparks(stage) {
  const canvas = stage.querySelector('canvas');
  const ctx = canvas.getContext('2d');
  const motion = matchMedia('(prefers-reduced-motion: reduce)');
  if (!ctx || navigator.connection?.saveData) return () => {};
  let width, height, visible = false, frame = 0, last = 0, tint = '#ff8032';
  const sparks = [];
  function spark(burst) {
    return {
      x: width * (.15 + Math.random()*.85), y: height * (.73 + Math.random()*.18),
      dx: -(burst ? 280 : 32) * (1+Math.random()*3), dy: -15 - Math.random() * (burst ? 175 : 64),
      life: 0, duration: burst ? .4+Math.random()*.6 : 1+Math.random()*2,
      bright: Math.random()>.64, size:.45+Math.random()*1.5
    };
  }
  function paint(time) {
    frame = requestAnimationFrame(paint);
    if (time-last<32) return;
    const dt = Math.min((time-last)/1000,.06);
    last = time;
    ctx.clearRect(0,0,width,height);
    if (sparks.length<40) sparks.push(spark(false));
    for (let i=sparks.length-1;i>=0;--i) {
      const s = sparks[i];
      s.life += dt;
      if (s.life>=s.duration || s.x<0) {sparks.splice(i,1);continue;}
      s.x += s.dx*dt;
      s.y += s.dy*dt;
      ctx.globalAlpha = Math.sin(Math.PI*s.life/s.duration)*.8;
      ctx.strokeStyle = s.bright ? '#ffe2a2' : tint;
      ctx.lineWidth = s.size;
      ctx.beginPath();
      ctx.moveTo(s.x,s.y);
      ctx.lineTo(s.x+s.dx*.024,s.y+s.dy*.024);
      ctx.stroke();
    }
  }
  function update() {
    const live = visible && !motion.matches && !document.hidden && !document.querySelector('dialog[open]');
    if (!live) {
      cancelAnimationFrame(frame);
      frame=0;
      ctx.clearRect(0,0,width,height);
    } else if (!frame) frame=requestAnimationFrame(paint);
  }
  new ResizeObserver(() => {
    width=canvas.width=stage.clientWidth;
    height=canvas.height=stage.clientHeight;
  }).observe(stage);
  new IntersectionObserver(entries => {
    visible=entries[0].isIntersecting;
    update();
  }).observe(stage);
  for (const panel of document.querySelectorAll('dialog')) panel.addEventListener('toggle',update);
  document.addEventListener('visibilitychange',update);
  motion.addEventListener('change',update);
  return color => {
    tint=color;
    if (frame && sparks.length<95) for(let n=0;n<56;n++) sparks.push(spark(true));
  };
}
