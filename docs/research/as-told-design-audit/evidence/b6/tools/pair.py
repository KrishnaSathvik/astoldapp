import sys
from PIL import Image, ImageDraw
# pair.py out.png img1 img2 ... (side by side, scaled to height H)
out=sys.argv[1]; ims=[Image.open(p).convert("RGB") for p in sys.argv[2:]]
H=900
ims=[i.resize((int(i.width*H/ max(i.height,1) if i.height>H*0.7 else i.width*H/1576), int(i.height*H/ max(i.height,1) if i.height>H*0.7 else i.height*H/1576))) for i in ims]
W=sum(i.width for i in ims)+20*(len(ims)-1)
c=Image.new("RGB",(W,max(i.height for i in ims)),(128,128,128)); x=0
for i in ims: c.paste(i,(x,0)); x+=i.width+20
c.save(out)
