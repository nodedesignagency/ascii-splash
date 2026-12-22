import cv2,numpy as np
from scipy import ndimage as ni
K=4
notch=[(300,115),(300,108),(295,105),(300,110),(305,115),(317,112),(325,113),(330,110),(325,108),(335,118),(340,125),(335,130),(325,120),(315,125),(315,120)]
ys=[128,128,131,140,145,152,157,162,161,155,157,156,147,145,140]
dock=[81,82,83,86,85,85,83,84,81,78,78,80,78,76,78]
poll=[236,237,236,241,246,247,245,262-12,252,250,250,248,246,247,241]
o=lambda p:(p[0]/3+95,p[1]/3+25)
M=[];L=[];P=[];vis=[]
for i in range(15):
    g=cv2.imread(f'g{i:02d}.png',0)
    bg=cv2.GaussianBlur(cv2.morphologyEx(g,cv2.MORPH_CLOSE,np.ones((61,61))),(0,0),15)
    G=cv2.resize(g,None,fx=K,fy=K,interpolation=cv2.INTER_CUBIC).astype(np.float32)
    B=cv2.resize(bg,None,fx=K,fy=K,interpolation=cv2.INTER_LINEAR).astype(np.float32)
    r=cv2.GaussianBlur(G/np.maximum(B,60),(0,0),1.6)
    m=(r<0.68)
    H,W=m.shape; yy,xx=np.mgrid[0:H,0:W]; X=xx/K;Y=yy/K
    m[Y>186.5]=0
    nx,ny=o(notch[i]); sx,sy=135.,ys[i]/3+25
    t=np.clip((X-sx)/(nx-sx),0,1); cur=sy+(ny-sy)*(t**1.9)+1.2*np.sin(np.pi*t)
    zone=(X>=sx)&(X<=nx+1)
    m[(X<=nx+1)&(X>sx-14)&(Y<cur)&(Y<sy+6)]=0
    leg=zone&(Y>=cur)&(Y<101)&(X>150)&(X<186)
    m|=zone&(Y>=cur)&(Y<101)&(X<188)
    m|=(X>150)&(X<200)&(Y>cur+1)&(Y<95)
    m=cv2.morphologyEx(m.astype(np.uint8),cv2.MORPH_OPEN,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(9,9)))
    lab,n=ni.label(m); sz=ni.sum(m,lab,range(1,n+1)); m=(lab==1+np.argmax(sz))
    # fill only small holes (keeps the gap under the tail)
    inv,n=ni.label(~m); s2=ni.sum(~m,inv,range(1,n+1))
    for k,a in enumerate(s2):
        if a<260*4 or (a<9000 and 150*K<ni.mean(xx,inv,k+1)<215*K and ni.mean(yy,inv,k+1)<105*K): m[inv==k+1]=1
    r2=r.copy(); bad=(leg&(r>0.5)); bad=cv2.dilate(bad.astype(np.uint8),np.ones((9,9)))&leg.astype(np.uint8)
    lum=cv2.inpaint(np.clip(r2*255,0,255).astype(np.uint8),bad,9,cv2.INPAINT_TELEA)
    part=np.zeros_like(m,np.uint8); part[m]=1
    part[m&(X<dock[i])&(Y<(103 if i not in (8,9,10,11,12) else 98))]=3
    top=np.where(m.any(0),m.argmax(0),H)
    band=(yy-top[None,:])<8.5*K
    part[m&(X>nx+1)&(X<poll[i])&band]=2
    M.append(m);L.append(lum);P.append(part)
    v=np.dstack([lum]*3); v[~m]=245; v[part==2]=(v[part==2]*.5+np.array([40,60,230])*.5); v[part==3]=(v[part==3]*.5+np.array([40,60,230])*.5)
    vis.append(cv2.resize(v,(480,320),interpolation=cv2.INTER_AREA))
np.savez_compressed('cut.npz',m=np.array(M),l=np.array(L),p=np.array(P))
s=np.full((5*320,3*480,3),245,np.uint8)
for i,c in enumerate(vis): s[(i//3)*320:(i//3+1)*320,(i%3)*480:(i%3+1)*480]=c
cv2.imwrite('m2.png',s)
