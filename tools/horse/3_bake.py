import cv2,numpy as np,struct
d=np.load('cut.npz');M,L,P=d['m'],d['l'],d['p'];K=4
X0,Y0,W,H=0,34,300,156;S=2
C=[[],[],[],[]]
for i in range(15):
    m=M[i].astype(np.float32);l=np.where(M[i],np.minimum(L[i]/255.,.62),0).astype(np.float32)
    nb=lambda a,s:cv2.GaussianBlur(a*m,(0,0),s)/np.maximum(cv2.GaussianBlur(m,(0,0),s),1e-3)
    mu=nb(l,34);sd=np.sqrt(np.maximum(nb((l-mu)**2,50),1e-5))
    ph=np.clip((nb(l,4)-mu)/(1.7*sd+.03),-1,1)
    dt=cv2.distanceTransform(M[i].astype(np.uint8),cv2.DIST_L2,5)
    R=26*K/2.;q=np.clip(dt/R,0,1);h=cv2.GaussianBlur(np.sqrt(1-(1-q)**2)*R,(0,0),6)
    gx=cv2.Sobel(h,cv2.CV_32F,1,0,ksize=5)/128.;gy=cv2.Sobel(h,cv2.CV_32F,0,1,ksize=5)/128.
    n=np.dstack([-gx,-gy,np.ones_like(gx)*.9]);n/=np.linalg.norm(n,axis=2,keepdims=True)
    lt=np.array([.3,-.8,.45]);lt/=np.linalg.norm(lt)
    sh=np.clip((n*lt).sum(2),0,1)
    t=np.clip(.06+.62*sh+.40*ph,0,1)*m
    # black points of a bay: mane, tail, lower legs, muzzle
    body=cv2.morphologyEx(M[i].astype(np.uint8),cv2.MORPH_OPEN,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(25*K//2*2+1,)*2))
    yy,xx=np.mgrid[0:m.shape[0],0:m.shape[1]]/K
    leg=(1-cv2.GaussianBlur(body.astype(np.float32),(0,0),6))*(yy>108)
    leg=leg*np.clip((yy-112)/26,0,1)
    black=np.maximum(leg,(P[i]>1).astype(np.float32))*m
    ds=lambda a:cv2.resize(a[Y0*K:(Y0+H)*K,X0*K:(X0+W)*K].astype(np.float32),(W//S,H//S),interpolation=cv2.INTER_AREA)
    c=ds(m)
    for k,a in enumerate((m,t,black)): C[k].append(ds(a))   # premultiplied by coverage
    C[3].append(ds((P[i]==3).astype(np.float32)))
a=np.stack([np.array(x) for x in C],1);b=(np.clip(a,0,1)*255+.5).astype(np.uint8)
open('../../prototype/horse.bin','wb').write(struct.pack('<4H',W//S,H//S,15,4)+b.tobytes());print(b.shape)
