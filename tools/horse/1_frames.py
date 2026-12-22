from PIL import Image
g = Image.open('muybridge-annie-g.gif')
for i in range(g.n_frames):
    g.seek(i)
    g.convert('L').save(f'g{i:02d}.png')
