import glob,random,os,datetime as D
from PIL import Image,ImageFilter
from concurrent.futures import ProcessPoolExecutor
src=sorted(glob.glob('demo/first/IMG*'))
def make(i):
    r=random.Random(i//4); f=r.choice(src); im=Image.open(f).convert('RGB'); s=r.uniform(.6,.9); w,h=int(im.width*s),int(im.height*s)
    x,y=r.randint(0,im.width-w-6),r.randint(0,im.height-h-6); k=i%4
    im=im.crop((x+k,y+k,x+k+w,y+k+h)).resize((1512,2016))
    if k==0: im=im.filter(ImageFilter.GaussianBlur(3))
    d=(D.datetime(2024,1,1)+D.timedelta(hours=i//4*7,seconds=k*3)).strftime('%Y:%m:%d %H:%M:%S')
    e=Image.Exif(); e[306]=d; q=e.get_ifd(0x8769); q[36867]=d; q[36868]=d
    im.save(f'/tmp/lib/B{i:05}.jpg',quality=85,exif=e)
if __name__=='__main__':
    os.makedirs('/tmp/lib',exist_ok=True)
    with ProcessPoolExecutor() as p: list(p.map(make,range(2000),chunksize=20))
