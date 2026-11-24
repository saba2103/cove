import os
H = os.path.dirname(os.path.abspath(__file__))
css = open(os.path.join(H, 'src/style.css')).read()
js = '\n'.join(open(os.path.join(H, 'src', f)).read() for f in ['data.js', 'icons.js', 'avatars.js', 'core.js', 'charts.js', 'spends.js', 'money.js', 'time.js', 'home.js', 'wave1.js', 'illo.js', 'wave2.js', 'wave3.js', 'wave4.js', 'boot.js'])
html = open(os.path.join(H, 'shell.html')).read().replace('/*CSS*/', css).replace('/*JS*/', js)
open(os.path.join(H, 'index.html'), 'w').write(html)
print(len(html))
