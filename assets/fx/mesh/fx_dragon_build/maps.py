from PIL import Image
I=lambda f,m='RGB':Image.open(f).convert(m); L=Image.LANCZOS
I('d_color.png').resize((1024,1024),L).save('fx_dragon_color.jpg',quality=90,subsampling=0); I('d_normal.png').resize((1024,1024),L).save('fx_dragon_normal.png',optimize=True); I('d_rough.png','L').resize((512,512),L).convert('RGB').save('fx_dragon_rough.png',optimize=True)
I('t_wing.png').resize((1024,1024),L).save('fx_dragon_wing.jpg',quality=88); I('t_coins_color.png').save('fx_hoard_color.jpg',quality=88); I('t_coins_normal.png').resize((512,512),L).save('fx_hoard_normal.png',optimize=True)
