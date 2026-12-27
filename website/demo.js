const previews = document.querySelectorAll('figcaption button');
for (const choice of previews) {
  choice.addEventListener('click', () => {
    for (const button of previews) {
      const selected = button === choice;
      button.setAttribute('aria-pressed', String(selected));
      document.getElementById(button.getAttribute('aria-controls')).hidden = !selected;
    }
  });
}

const slider = document.querySelector('#load');
const amount = document.querySelector('#amount');
const motion = matchMedia('(prefers-reduced-motion: reduce)');
const hint = document.querySelector('.demo-copy p');
const normalHint = hint.textContent;

// Each row is an eight-frame strip rendered from the app's own poses.
function poses(runner, cycles) {
  const cat = [0, 2, 4, 5, 6, 8, 10, 11];
  const glide = (1 + Math.round(Math.max(0, 1.5 - cycles) * 10) / 4) / 8;
  return Array.from({ length: 8 }, (_, i) => {
    let offset = i / 8;
    if (runner.matches('.cat')) offset = cat[i] / 12;
    if (runner.matches('.swallow') && i) offset = glide + (i - 1) * (1 - glide) / 7;
    return { backgroundPositionX: (100 * i / 7) + '%', offset, easing: 'step-end' };
  });
}

const runners = Array.from(document.querySelectorAll('.runner'), runner => ({
  runner, stride: runner.animate(poses(runner, 3), { duration: 1000, iterations: Infinity }),
}));

function simulate() {
  const load = slider.valueAsNumber;
  const cycles = 3 - 2 * load / 100;
  amount.value = load + '%';
  for (const { runner, stride } of runners) {
    if (runner.matches('.swallow')) stride.effect.setKeyframes(poses(runner, cycles));
    stride.updatePlaybackRate(runner.matches('.cat,.hare,.swallow') ? cycles : (cycles + 1) / 2);
  }
}

function respectMotion() {
  for (const { stride } of runners) {
    if (motion.matches) {
      stride.pause();
      stride.currentTime = 0;
    } else {
      stride.play();
    }
  }
  slider.disabled = motion.matches;
  hint.textContent = motion.matches ? '已跟随系统减少动态效果，显示静态图标。' : normalHint;
}
slider.addEventListener('input', simulate);
motion.addEventListener('change', respectMotion);
simulate();
respectMotion();
