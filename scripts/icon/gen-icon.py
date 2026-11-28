import math
# superellipse body (macOS-like squircle), 824 box at (100,100)
def squircle(cx,cy,half,n=5,steps=360):
    pts=[]
    for i in range(steps):
        t=2*math.pi*i/steps
        c,s=math.cos(t),math.sin(t)
        x=cx+half*math.copysign(abs(c)**(2/n),c)
        y=cy+half*math.copysign(abs(s)**(2/n),s)
        pts.append(f"{x:.1f},{y:.1f}")
    return "M"+" L".join(pts)+"Z"
import sys
SMALL=len(sys.argv)>1
body=squircle(512,512,452 if SMALL else 412)
# moon: disc minus bite; sun in the bite
MX,MY,MR=490,540,262
BX,BY,BR=596,434,222
SX,SY,SR=606,424,122
GT='translate(512,512) scale(1.12) translate(-512,-512) translate(26,-26)' if SMALL else 'translate(26,-26)'
SHD='' if SMALL else f'<path d="{body}" fill="#000" opacity="0.32" filter="url(#sh)" transform="translate(0,12)"/>'
svg=f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
<defs>
<linearGradient id="body" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#17655F"/><stop offset="1" stop-color="#0B3A38"/></linearGradient>
<linearGradient id="moon" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFF6E4"/><stop offset="1" stop-color="#EBDDBF"/></linearGradient>
<radialGradient id="sun" cx="0.4" cy="0.35" r="0.8"><stop offset="0" stop-color="#FF9A5C"/><stop offset="1" stop-color="#F0572F"/></radialGradient>
<filter id="sh" x="-20%" y="-20%" width="140%" height="150%"><feGaussianBlur stdDeviation="14"/></filter>
<mask id="crescent"><rect width="1024" height="1024" fill="#000"/><circle cx="{MX}" cy="{MY}" r="{MR}" fill="#fff"/><circle cx="{BX}" cy="{BY}" r="{BR}" fill="#000"/></mask>
<clipPath id="clip"><path d="{body}"/></clipPath>
</defs>
{SHD}
<path d="{body}" fill="url(#body)"/>
<g clip-path="url(#clip)"><path d="{body}" fill="none" stroke="#fff" stroke-opacity="0.14" stroke-width="3" transform="translate(0,2)"/></g>
<g transform="{GT}"><rect width="1024" height="1024" fill="url(#moon)" mask="url(#crescent)"/>
<circle cx="{SX}" cy="{SY}" r="{SR}" fill="url(#sun)"/></g>
</svg>'''
open("AppIcon-small.svg" if SMALL else "AppIcon.svg","w").write(svg)
