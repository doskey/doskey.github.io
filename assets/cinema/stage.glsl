// The stage is in metres, with the camera at the origin in the reference shot.
// Painted set pieces supply the high-frequency detail, while the table, glass,
// practical lights and road are analytic surfaces shared by secondary rays.
float glow(vec2 d,vec2 radius) {
    vec2 q=d/radius;
    return 1./sq(1.+dot(q,q));
}
float segment(vec2 p, vec2 a, vec2 b) {
    vec2 ab=b-a;
    return length(p-a-ab*sat(dot(p-a,ab)/dot(ab,ab)));
}
float fresnel(vec3 n,vec3 v,float f0) {
    return f0+(1.-f0)*pow(1.-sat(dot(n,v)),5.);
}

vec3 lampPosition() {
    if(shot==1)return direction(vec2(1440.,385.))*.76;
    if(shot==3)return direction(vec2(1252.,465.))*.95;
    return direction(vec2(1190.,406.))*.88;
}

float deskShadow(vec3 p,vec3 rd,float limit) {
    float d=farPlane;
    if(shot==0) {
        // Ellipsoidal occluder for the sleeping cat.
        vec3 radii=vec3(.095,.052,.046);
        vec3 origin=(p-vec3(-.012,-.343,.826))/radii;
        vec3 v=rd/radii;
        vec2 s=sphereSpan(origin,normalize(v),vec3(0.),1.);
        if(s.y>0.)d=max(0.,s.x)/length(v);
        d=min(d,boxHit(p,rd,vec3(-.057,-.375,.763),vec3(.122,.019,.041)));
    }
    if(shot==1) {
        d=boxHit(p,rd,vec3(-.09,-.23,.756),vec3(.073,.067,.032));
        d=min(d,boxHit(p,rd,vec3(.133,-.285,.747),vec3(.065,.02,.033)));
    }
    if(shot==3)d=boxHit(p,rd,vec3(-.023,-.34,.751),vec3(.11,.027,.034));
    return d<limit ? .32 : 1.;
}

vec3 roomReflection(vec3 origin,vec3 ray) {
    vec3 c=vec3(.002,.006,.013);
    vec3 light=lampPosition();
    if(boxHit(origin,ray,light,vec3(shot==0?.124:.038,.006,.018))<farPlane)
        return amber*3.;
    if(ray.z<-.01) {
        // A mullioned window behind the viewer, reflected by display glass.
        float t=(-1.1-origin.z)/ray.z;
        vec3 hit=origin+ray*t;
        vec2 q=hit.xy+vec2(.78,.2);
        if(abs(q.x)<1.6 && abs(q.y)<1.2) {
            vec2 bars=abs(fract(q/vec2(.38,.52))-.5);
            float lightMask=1.-smoothstep(.422,.47,max(bars.x,bars.y));
            c+=lightMask*mix(vec3(.027,.084,.12),vec3(.24,.35,.43),sat(q.y+.17));
        }
        vec2 spec=hit.xy-vec2(-.47+.14*look.x,.54);
        c+=vec3(.36,.55,.74)*exp(-abs(spec.x+.3*spec.y)*5.);
    }
    if(ray.z>.002){
        float t=(.964-origin.z)/ray.z;
        if(t>.001){
            vec2 px=project(origin+ray*t);
            if(px.x>0.&&px.y>0.&&px.x<size.x&&px.y<size.y)c+=imageAt(px,3.)*.72;
        }
    }
    return c;
}

// Direct light, normalized GGX specular and a traced reflection on varnish.
// The narrow grain and longer grooves use the tabletop's own UV coordinates.
vec3 desk(vec3 rd,vec3 base) {
    float floorY=shot==0?-.383:shot==1?-.300:-.36;
    vec3 p=camera+rd*((floorY-camera.y)/rd.y);
    vec2 q=p.xz*vec2(84.,830.);
    float grain=noise(vec3(q,1.))-.5;
    float grain2=noise(vec3(q*vec2(.19,.12),.3))-.5;
    vec3 n=normalize(vec3(.02*grain2,1.,grain*.055+grain2*.035));
    vec3 offset=lampPosition()-p;
    vec3 light=normalize(offset);
    vec3 halfV=normalize(light-rd);
    float nl=sat(dot(n,light)),nv=max(.05,-dot(n,rd)),nh=sat(dot(n,halfV));
    float a2=.032;
    float distribution=a2/(PI*sq(nh*nh*(a2-1.)+1.));
    float g=1./(4.*mix(nv,1.,.18)*mix(nl,1.,.18));
    float f=fresnel(halfV,-rd,.047);
    float visibility=deskShadow(p+n*.0001,light,length(offset));
    float intensity=nl*.023/(dot(offset,offset)+.036);
    vec3 reflected=roomReflection(p,reflect(rd,n));
    vec3 res=base*(.94+.13*grain+.15*grain2+.22*visibility*intensity);
    res+=amber*visibility*intensity*(.12+f*g*distribution);
    res+=reflected*fresnel(n,-rd,.04)*.72;
    return res;
}

// Glass beads sit on the outer face of the window. Intersect a spherical cap,
// refract at the air/water boundary and send that ray into the bay.
vec3 rainRay(vec2 p,vec3 rd,out vec3 highlights){
    vec2 grid=vec2(31.,103.);
    vec2 id=floor(p/grid);
    float time=clockTime*(.19+.16*hash(vec2(id.x,.3)))+hash(vec2(id.x,1.));
    vec2 g=p/grid-vec2(0.,time);
    id=floor(g);
    float r=hash(id);
    float shift=.18+.64*hash(id+13.);
    float wobble=.02*sin(time*29.+r*12.);
    vec2 q=(fract(g)-vec2(shift+wobble,.52))*grid;
    float radius=.7+1.85*r;
    float strand=exp(-sq(q.x*1.7))*(1.-smoothstep(2.,46.,-q.y))*step(q.y,0.);
    highlights=vec3(.14,.29,.52)*strand*(.3+.7*r);
    if(r<.34 || dot(q,q)>radius*radius*1.24)return rd;
    vec3 center=direction(p-q)*1.12;
    vec3 origin=direction(p)*1.12-rd*.019;
    float rad=radius*1.12/lens;
    vec2 chord=sphereSpan(origin,rd,center,rad);
    if(chord.x<=0.)return rd;
    vec3 n=normalize(origin+rd*chord.x-center);
    vec3 reflected=reflect(rd,n);
    highlights+=vec3(.44,.75,1.3)*phase(reflected,normalize(vec3(-.31,1.,-.6)),10.);
    highlights+=fresnel(n,-rd,.035)*vec3(.10,.30,.44);
    return normalize(mix(rd,refract(rd,n,.75),.38));
}

// Exhaust is an expanding plume of scattering vapour. Bound integration to a
// ray/ellipsoid interval so no smoke or dynamic lights cross the foreground.
vec3 mist(vec3 rgb, vec3 rd, vec2 nozzle) {
    vec3 center=direction(nozzle+vec2(38.,-8.))*.791;
    vec3 axes=vec3(.081,.025,.051);
    vec3 origin=(camera-center)/axes;
    vec3 v=normalize(rd/axes);
    vec2 range=sphereSpan(origin,v,vec3(0.),1.);
    if(range.x<=0.)return rgb;
    float density=0.;
    for(int i=0;i<8;i++) {
        vec3 local=origin+v*mix(range.x,range.y,(float(i)+.5)/8.);
        float field=fbm(local*vec3(2.4,1.65,1.9)-vec3(clockTime*1.1,clockTime*.49,.0));
        density+=max(0.,field-.34)*max(0.,1.-dot(local,local))*smoothstep(-.58,-.18,local.x);
    }
    float opacity=1.-exp(-density*.29*(range.y-range.x));
    return mix(rgb,vec3(.155,.13,.155)+sparkColor*flash*.21,opacity);
}

vec3 road(vec2 pixel,vec3 rd,vec3 base) {
    const float floorY=-.275;
    vec3 p=camera+rd*((floorY-camera.y)/rd.y);
    vec3 grain=vec3(p.xz*vec2(63.,105.),0.);
    float wet=smoothstep(.28,.67,fbm(grain*.23));
    vec2 bumps=vec2(noise(grain),noise(grain.yxz*3.4))-.5;
    vec3 n=normalize(vec3(bumps.x*.022,1.,bumps.y*.045));
    vec3 reflected=reflect(rd,n);
    vec3 bounce=vec3(0.);
    bool blocked=false;
    if(reflected.z>.02){
        float d=(.84-p.z)/reflected.z;
        vec3 q=p+reflected*d;
        vec2 pos=project(q);
        if(d>.0 && pos.x>986. && pos.x<1591. && pos.y<823. && pos.y>565.) {
            int id=materialAt(pos);
            if(id==4||id==5||id==3||id==9){
                bounce=imageAt(pos,1.3+1.9*(1.-wet));
                blocked=true;
                if(id==4)bounce+=vec3(1.,.013,.004);
            }
        }
    }
    if(!blocked)bounce=bayRadiance(p+.0001*n,reflected,farPlane);
    float f=fresnel(n,-rd,.056);
    vec3 color=base*(.92+.14*bumps.y)+bounce*f*(.22+wet*.74);
    float red=glow(pixel-vec2(1410.,855.),vec2(51.,81.))+glow(pixel-vec2(1572.,861.),vec2(24.,89.));
    color+=vec3(.48,.016,.008)*red*(.09+wet)*(.8+.2*sin(clockTime*1.4));
    return color;
}

vec3 instrumentation(vec2 p,vec3 base) {
    vec2 st=p-vec2(1026,443);
    vec2 uvScope=mat2(131.,-9.,38.,168.)*st/22350.;
    vec2 cell=abs(fract(uvScope*vec2(10.,8.))-.5);
    float graticule=smoothstep(.45,.50,max(cell.x,cell.y));
    float x=uvScope.x;
    float sweep=fract(clockTime*.57);
    float distanceBehind=fract(sweep-x);
    float wave=sin(x*19.-clockTime*2.)*.115 + .043*sin(x*39.+clockTime);
    float delta=abs(uvScope.y-.5-wave);
    float strength=exp(-distanceBehind*2.9);
    vec3 signal=jade*(2.8*exp(-delta*158.)+.28*exp(-delta*30.))*strength;
    signal+=jade*exp(-distanceBehind*130.)*.16;
    return base*.035+vec3(.003,.018,.022)+graticule*vec3(.006,.023,.019)+signal;
}

vec3 renderScreen(vec2 p,vec3 rd,vec3 color,int id){
    vec3 surface=camera+rd*((.885-camera.z)/rd.z);
    vec3 normal=normalize(vec3(.022*look.x,shot==1?.30:.02,-1.));
    if(shot==0 && p.x<990.)normal.x=.30;
    if(shot==0 && p.x>1410.)normal.x=-.31;
    if(shot==3 && p.y>700.)normal.y=.64;
    normal=normalize(normal);
    vec3 reflected=reflect(rd,normal);
    vec3 mirror=roomReflection(surface,reflected);
    if(id==8)color=instrumentation(p,color);
    if(id==7 && p.x>1140. && (p.x<1298.||p.x>1329.||p.y>620.)){
        // The monitor's landscape is a second camera, with its own sunset.
        vec3 lake=normalize(vec3((p-vec2(1219,573))*vec2(1.,-1.),330.));
        vec3 q=lake*(-3./lake.y);
        vec3 r=reflect(lake,seaNormal(q.xz*vec2(1.6,2.),clockTime*.69));
        vec2 above=vec2(1219,573)+r.xy*vec2(330.,-330.)/r.z;
        color+=imageAt(above,1.1)*.18+amber*.83*phase(r,normalize(vec3(0.,.069,1.)),700.);
    }
    float scan=.975+.025*sin(PI*p.y);
    if(shot==0 && p.x>996. && p.x<1400.)
        color+=amber*glow(p-vec2(1220,555),vec2(60,28))*(.26+.06*sin(clockTime*.48));
    if(shot==3){
        float light=glow(p-vec2(1378.+88.*sin(clockTime*.22),492.),vec2(171.,86.));
        color*=1.+light*.105;
        color+=amber*.042*light;
        if(id==3)color+=jade*.28*glow(p-vec2(1100.+140.*fract(clockTime*.3),781.),vec2(4.,3.));
    }
    return color*scan*1.07+mirror*(.071+fresnel(normal,-rd,.049));
}

void main() {
    vec2 film=crop.xy+vec2(uv.x,1.-uv.y)*crop.zw;
    principal=shot==2?vec2(1135.,447.):vec2(1196.,shot==1?277.:261.);
    waterY=shot==2?-156.:-104.;
    float t=clockTime;
    camera=vec3(look.x*.008+sin(t*.17)*.0016,look.y*.005,.033*dolly);
    vec3 rd=normalize(direction(film));
    // Move the camera in world space. The background and near objects have
    // independent depths, so out-of-plane reflections shift with the viewer.
    vec2 p=project(camera+rd*((.84-camera.z)/rd.z));
    vec3 base=imageAt(p,0.);
    int id=materialAt(p);
    float period=shot==2?8.5:13.7;
    seed=floor(t/period)+float(shot)*2.;
    float burnIn=shot==0?1.65:shot==1?4.15:shot==2?2.35:3.25;
    age=mod(t,period)-burnIn;
    if(cue>=0. && cue<6.3){age=cue-1.22;seed+=5.;}
    float x=shot==2 ? mix(958.,1340.,hash(vec2(seed,2.))) : mix(1114.,1315.,hash(vec2(seed,3.)));
    float y=shot==2 ? 245.+44.*hash(vec2(seed,4.)) : (shot==1?218.:194.);
    // Short landscape crops above the desk have less sky for the burst.
    y=max(y,min(shot==2?365.:253.,crop.y+.14*crop.w));
    burst=direction(vec2(x,y))*1370.;
    sparkColor=shot==0?vec3(.21,.76,1.):shot==1?vec3(.25,1.,.71):
               shot==2?vec3(1.,.45,.12):vec3(1.,.34,.205);
    if(mod(seed,2.)>0.)sparkColor=mix(sparkColor,vec3(1.,.61,.27),.7);
    flash=exp(-max(age,0.)*3.5)*smoothstep(-.06,.065,age);
    vec3 col=base;
    if(id==6){
        col=road(p,rd,base);
    }else if(id==1){
        vec3 spec=vec3(0.);
        vec3 view=rd;
        vec3 origin=camera;
        if(shot!=2){
            view=rainRay(p,rd,spec);
        }
        vec3 bay=outside(origin,view);
        if(shot==2){
            // Keep the near foliage in silhouette against the open sky.
            float tree=smoothstep(1393.,1580.,p.x)*(1.-smoothstep(253.,469.,p.y));
            float blend=max(tree,1.-smoothstep(611.,919.,p.x));
            col=mix(bay,base,blend);
        }else{
            float skyline=1.-smoothstep(385.,554.,p.y);
            vec3 glass=roomReflection(direction(p)*1.12,reflect(rd,vec3(0.,0.,-1.)));
            col=mix(base,bay*vec3(.78,.88,.99),skyline*.974)+glass*.029+spec;
        }
    }else if(id==2){
        col=desk(rd,base);
    }else if(id==5 || (id==3 && shot==2)){
        vec3 hit=camera+rd*((.84-camera.z)/rd.z);
        vec2 local=(p-vec2(1316.,709.))/vec2(345.,140.);
        vec3 n=normalize(vec3(local.x,clamp(-local.y*1.22,.18,1.),-.53));
        vec3 bounce=reflect(rd,n);
        vec3 env=bayRadiance(hit,normalize(vec3(bounce.xy,abs(bounce.z)+.28)),farPlane);
        float f=fresnel(n,-rd,id==3?.17:.05);
        col=base*(1.04+.28*flash)+env*f*(id==5?.49:.72);
        col+=vec3(.22,.41,.53)*phase(bounce,normalize(vec3(-.6,.74,-.1)),130.);
    }else if(id==3||id==7||id==8||id==11){
        col=renderScreen(p,rd,base,id);
    }else if(id==4){
        if(shot==2){
            col+=vec3(1.5,.025,.004)*base.r*(.8+.2*sin(t*1.4));
        }else{
            vec3 n=normalize(vec3(.31, .21+.2*sin(p.x*.038),-1.));
            vec3 spec=roomReflection(direction(p)*.8,reflect(rd,n));
            col=base*1.12+spec*.12+base*base*.24;
        }
    }else if(id==10){
        float sweep=exp(-sq((p.x-925.-440.*fract(t*.13))/64.));
        col=base*(1.+.12*sweep)+sweep*jade*.029;
    }else if(id==9)col=base*1.055;
    if(shot!=2){
        vec2 l=project(lampPosition());
        if(shot==0){
            float line=segment(p,vec2(1045.,406.),vec2(1331.,406.));
            col+=amber*(1.2*exp(-line*.29)+.065*exp(-line*.034));
            col+=amber*.09*glow(p-vec2(1182.,747.),vec2(158.,39.));
        }else if(shot==1){
            col+=amber*(.47*glow(p-l,vec2(82.,32.))+.072*glow(p-l,vec2(150.,134.)));
            col+=jade*(.65+.6*sin(t*4.))*glow(p-vec2(1385.,761.),vec2(3.,3.));
        }else{
            col+=amber*.05*glow(p-vec2(1204.,668.),vec2(296.,64.));
            col+=amber*(.85+.24*sin(t*1.4))*glow(p-vec2(958.,467.),vec2(6.,7.));
        }
        // Warm air and specks visible in the light cone.
        vec2 center=p-l;
        float beam=exp(-sq((center.x+center.y*.31)/(60.+abs(center.y)*.46)));
        beam*=smoothstep(-6.,59.,center.y)*(1.-smoothstep(220.,439.,center.y));
        vec2 grain=p/45.+vec2(.19*sin(.67*t+p.y*.021),.13*t);
        vec2 off=fract(grain)-vec2(.1+.78*hash(floor(grain)),.1+.78*hash(floor(grain)+1.));
        float speck=exp(-dot(off,off)*1090.)*hash(floor(grain));
        col+=amber*beam*(.025+.51*speck)*(shot==1?1.:.35);
        col+=sparkColor*flash*glow(p-vec2(x,y),vec2(426.,289.))*.028;
    }else{
        if(p.y>744.&&p.y<873.&&p.x>1330.){
            col=mist(col,rd,vec2(1415,789));
            col=mist(col,rd,vec2(1563,782));
        }
        col+=vec3(.61,.015,.003)*(.83+.17*sin(1.4*t))*
          (glow(p-vec2(1384.,717.),vec2(45.,14.))+glow(p-vec2(1561.,712.),vec2(27.,12.)));
    }
    // Preserve negative space and avoid a second horizon behind the live copy.
    col=mix(base,col,smoothstep(470.,805.,p.x));
    frag=vec4(clamp(col,vec3(0.),vec3(12.)),1.);
}
