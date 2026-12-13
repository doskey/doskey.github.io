#version 300 es
precision highp float;
precision highp sampler3D;
precision highp usampler2D;

// World axes: X across the bay, Y up, Z into the shot. World units are metres.
// Work in linear radiance until the final composite. Only the camera uses pixels.
uniform sampler2D plate;
uniform usampler2D materials;
uniform sampler3D turbulence;
uniform int shot;
uniform float clockTime;
uniform vec4 crop;
uniform vec2 look;
uniform float dolly;
uniform float cue;
in vec2 uv;
out vec4 frag;
const vec2 size = vec2(1672., 941.);
const float lens = 1100.;
const float PI = 3.14159265;
const vec3 amber = vec3(1., .48, .16);
const vec3 ice = vec3(.16, .62, 1.);
const vec3 jade = vec3(.19, 1., .68);
const float farPlane = 1.e5;
float waterY;
vec2 principal;
vec3 camera;
vec3 burst;
vec3 sparkColor;
float age;
float flash;
float seed;
float sat(float x) { return clamp(x, 0., 1.); }
float sq(float x) { return x*x; }
vec3 lin(vec3 c) { return c*c; }
float hash(vec2 p) {
    vec3 p3 = fract(p.xyx * vec3(.1031,.1030,.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
float noise(vec3 p) { return textureLod(turbulence, p / 64., 0.).r; }
float fbm(vec3 p) {
    return .53*noise(p) + .27*noise(p*2.04+2.4) + .14*noise(p*4.1) + .06*noise(p*8.2+5.);
}
vec3 direction(vec2 pixel) { return vec3((pixel - principal) * vec2(1.,-1.),lens) / lens; }
vec2 project(vec3 p) { return principal + vec2(1.,-1.) * p.xy * lens / max(.01, p.z); }
vec3 imageAt(vec2 p, float lod) { return lin(textureLod(plate,p/size,lod).rgb); }
int materialAt(vec2 p) { return int(textureLod(materials,p/size,0.).r); }

// Slab intersections, shared by the towers, desk occluders and mirror rays.
float boxHit(vec3 ro, vec3 rd, vec3 center, vec3 halfExtent) {
    vec3 inv = 1. / mix(rd,vec3(1.e-6),lessThan(abs(rd),vec3(1.e-6)));
    vec3 v = (center-ro)*inv, w = halfExtent*abs(inv);
    vec3 lower = v-w, upper = v+w;
    float a = max(lower.x,max(lower.y,lower.z));
    float b = min(upper.x,min(upper.y,upper.z));
    return a > .0001 && a < b ? a : farPlane;
}
vec2 sphereSpan(vec3 ro, vec3 rd, vec3 center, float radius) {
    vec3 v = center - ro;
    float b = dot(rd,v);
    vec3 offset = v - b*rd;
    float d = radius*radius - dot(offset,offset);
    if (d <= 0.) return vec2(-1.);
    float h = sqrt(d);
    return vec2(b-h,b+h);
}
float phase(vec3 rd, vec3 lightDir, float sharpness) {
    vec3 d = rd - lightDir;
    return 1. / (1. + dot(d,d)*sharpness);
}

// Moonlit sky, cloud deck and layered distant ridgelines.
vec3 sky(vec3 rd) {
    float t = clockTime;
    vec3 moonDir = normalize(vec3(shot == 2 ? .14 : .151, shot == 2 ? .256 : .097,1.));
    float above = max(rd.y,0.);
    vec3 col = mix(vec3(.064,.166,.27), vec3(.003,.012,.035),1.-exp(-above*8.5));
    vec2 field = rd.xy / max(.05,rd.z) * 330.;
    vec2 cell = floor(field);
    float star = hash(cell);
    float d = length(fract(field)-vec2(.2+.6*hash(cell+1.),.2+.6*hash(cell+2.)));
    col += vec3(.75,.9,1.) * smoothstep(.975,1.,star)*exp(-d*d*32.)
           * (.7+.3*sin(t*1.6+star*4000.))*smoothstep(.04,.21,rd.y);
    float haze = phase(rd,moonDir,190.);
    col += vec3(.046,.094,.165)*haze;
    vec2 moon = (rd.xy/rd.z - moonDir.xy/moonDir.z)*lens;
    float radius = shot==2 ? 25. : 14.;
    float disc = 1.-smoothstep(radius-.65,radius+.65,length(moon));
    float lit = smoothstep(radius-.4,radius+1., length(moon + vec2(.3,-.25)*radius));
    col = mix(col, vec3(3.7,3.12,2.15),disc*lit);
    vec3 q = vec3(rd.x*8.+t*.013, rd.y*32., 4.+t*.009);
    q.y+=1.8*fbm(q*.67);
    float cloud = fbm(q);
    col = mix(col, vec3(.006,.017,.042)+vec3(.055,.105,.15)*haze,
              .74*smoothstep(.48,.72,cloud));
    col += (.014 + .08*haze)*ice*exp(-abs(cloud-.515)*39.);
    for(int j=0;j<3;j++) {
        float i=float(j);
        float h=(.128-.026*i)*fbm(vec3(rd.x*(13.+i*4.),2.1+i*21.,.5))-.017*i;
        h+=.007*noise(vec3(rd.x*296.,i*6.,.8));
        col=mix(col,vec3(.019,.052,.089)*(1.-.32*i),1.-smoothstep(h,h+.002,rd.y));
    }
    return col;
}

// Analytic 3D burst. The trail endpoints follow the same drag and gravity as
// the individual sparks. Integrate scattering only along the visible smoke chord.
vec3 fireworks(vec3 ro, vec3 rd, float limit, vec3 behind) {
    if(age< -1.25 || age>5.) return behind;
    float a=max(0.,age);
    vec3 center=burst + vec3(4.*a,-5.3*a*a,0.);
    vec3 to=center-ro;
    float range=dot(to,rd);
    if(range<0. || range>limit+190.)return behind;
    if(age<0.) {
        vec3 point=burst+vec3(age*7.,168.*age,0.);
        vec3 dif=point-ro;
        float h=dot(dif,rd);
        vec3 e=dif-h*rd;
        float r2=dot(e.xz,e.xz)+sq(min(e.y,0.))+.005*sq(max(e.y,0.));
        return behind + amber*(1.8/(1.+r2*.8)+.09/(1.+r2*.016))*smoothstep(-1.25,-1.,age);
    }
    vec3 line=to-range*rd;
    float shellSize=shot==1 ? 111. : shot==2 ? 179. : 143.;
    float radius=shellSize*(1.-exp(-1.55*a));
    float distanceToCenter=length(line);
    if(distanceToCenter>320.)return behind;
    vec3 glow=sparkColor*(2.8*flash/(1.+sq(distanceToCenter/11.))+
                           .16*exp(-.85*a)/(1.+sq(distanceToCenter/92.)));
    vec3 smokeCenter=burst+vec3(16.*a,14.*a,-3.*a);
    float smokeRadius=30.+58.*(1.-exp(-a))+13.*a;
    vec2 bounds=sphereSpan(ro,rd,smokeCenter,smokeRadius);
    if(bounds.y>0.) {
        const int samples=8;
        float stepSize=(min(limit,bounds.y)-bounds.x)/float(samples);
        float density=0.;
        if(stepSize>0.) for(int i=0;i<samples;i++) {
            vec3 local=(ro+rd*(bounds.x+stepSize*(float(i)+.5))-smokeCenter)/smokeRadius;
            vec3 q=local*2.9+vec3(seed*4., -a*.36, a*.12);
            q.x+=.42*sin(q.y+a);
            float field=fbm(q);
            density+=max(0.,field-.285)*max(0.,1.-dot(local,local))*stepSize*.052;
        }
        float scatter=(1.-exp(-density))*smoothstep(0.,.29,a)*(1.-smoothstep(1.4,5.,a));
        behind=mix(behind,vec3(.075,.096,.13)+sparkColor*(.055+1.8*exp(-1.85*a)),scatter);
    }
    if(a<3.95 && distanceToCenter<radius+22.) {
        float old=max(a-(.21+.28*a),0.);
        float r0=shellSize*(1.-exp(-1.55*old));
        vec3 oldCenter=vec3(4.*(old-a),5.3*(a*a-old*old),0.);
        for(int i=0;i<88;i++){
            float n=float(i);
            float k=(n+.5)/88.;
            float y=2.*k-1.;
            float azimuth=n*2.4+seed*30.;
            float speed=.54+.46*hash(vec2(n,seed));
            vec3 v=vec3(cos(azimuth)*sqrt(1.-y*y),y,sin(azimuth)*sqrt(1.-y*y))*speed;
            if(shot==1 && i<54){
                float ring=2.*PI*n/54.;
                v=vec3(cos(ring),.77*sin(ring),.64*sin(ring));
            }
            vec3 head=to+v*radius;
            vec3 trail=oldCenter+v*(r0-radius);
            vec3 b=head-dot(head,rd)*rd;
            vec3 l=trail-dot(trail,rd)*rd;
            float f=sat(-dot(b,l)/max(.001,dot(l,l)));
            vec3 e=b+l*f;
            float dist=dot(e,e);
            if(dist<160. && dot(head,rd)<limit){
                float life=1.-smoothstep(1.1+speed,2.1+1.85*speed,a);
                float sparkle=.64+.36*sin(n*seed+clockTime*(7.+k*17.)+f*7.);
                float core=2.55/(1.+dot(b,b)*.73);
                float streak=(1.-f)*(.72/(1.+dist*1.3)+.074/(1.+dist*.052));
                glow+=mix(sparkColor,vec3(1.),.23*k)*(core+streak)*life*sparkle*smoothstep(0.,.2,a);
            }
        }
    }
    return behind+glow*(1.-smoothstep(4.,5.,a))*(1.-smoothstep(165.,319.,distanceToCenter));
}

// The nearest facade occludes the more distant rows, for the camera and
// reflected rays alike. Skip boxes outside the ray's column span at each row.
vec3 bayRadiance(vec3 ro, vec3 rd, float limit) {
    limit=min(limit,farPlane);
    float best=limit;
    vec3 hit=vec3(0.), extent=vec3(0.);
    float key=0.;
    if(rd.z>.06 && rd.y<.21) {
        for(int row=0;row<4;row++){
            float r=float(row);
            float z=1650.+r*218.;
            float pitch=47.+r*4.;
            float x=ro.x+rd.x*((z-ro.z)/rd.z);
            float first=floor(x/pitch);
            for(int j=0;j<2;j++){
                float id=first+(j==0 ? 0. : sign(rd.x));
                vec2 pair=vec2(id+215.,r+41.);
                float rnd=hash(pair);
                float h=19.+(31.+18.*r)*hash(pair+10.)+147.*pow(hash(pair+17.),9.);
                h*=.46+.54*smoothstep(-390.,20.,id*pitch);
                if(rnd>.93)h*=.32;
                vec3 halfBox=vec3(.46*pitch*(.58+.42*rnd),h*.5,15.+rnd*7.);
                vec3 pos=vec3((id+.5)*pitch,waterY+halfBox.y,z+halfBox.z);
                float d=boxHit(ro,rd,pos,halfBox);
                if(h>113. && d>=best){
                    float crown=15.+rnd*25.;
                    pos.y=waterY+h+crown*.5;
                    halfBox*=vec3(.55,1.,.75);
                    halfBox.y=crown*.5;
                    d=boxHit(ro,rd,pos,halfBox);
                    if(d>=best){
                        pos.y+=halfBox.y+12.;
                        halfBox=vec3(1.45,12.,1.45);
                        d=boxHit(ro,rd,pos,halfBox);
                    }
                }
                if(d<best){
                    best=d; hit=ro+rd*d-pos; extent=halfBox; key=rnd;
                }
            }
            if(best<limit)break;
        }
    }
    vec3 col;
    if(best<limit){
        bool side=abs(hit.x)>extent.x-.005;
        vec2 face=vec2(side?hit.z:hit.x,hit.y)+extent.xy;
        float mist=sat((best-1200.)/2200.);
        vec2 grid=face/vec2(5.5+key*3.,6.6+key*2.);
        vec2 id=floor(grid);
        float room=hash(id+floor(key*285.));
        vec2 delta=abs(fract(grid)-.5);
        float pane=(1.-smoothstep(.18,.38,delta.x))*(1.-smoothstep(.11,.36,delta.y));
        float on=smoothstep(.54,.74,room)*(.9+.1*sin(room*335.+clockTime*.74));
        vec3 light=mix(amber,vec3(.35,.78,1.),step(.72,hash(floor(id/3.)+key)));
        col=vec3(.003,.008,.018)*(.5+key+face.y*.006);
        col+=light*on*pane*(.25+room*.64)+.01*light*on;
        if(key>.77 && abs(hit.x)>extent.x-1.9)col+=.14*ice;
        col*=side?.55:1.;
        col+=ice*.034*flash;
        col=mix(col,vec3(.026,.063,.124),mist*.32);
        if(face.y<4.)col+=amber*(.24+hash(floor(face/5.)+key))*.48;
        if(hit.y>extent.y-2. && abs(hit.x)<2. && key>.45)
            col+=vec3(2.,.06,.018)*smoothstep(-.4,.7,sin(3.*clockTime+key*18.));
    } else col=sky(rd);
    return fireworks(ro,rd,best,col);
}

// Analytic height gradients from crossing wave trains. Trace the secondary
// ray back into the same city, including the burst, instead of flipping pixels.
vec3 seaNormal(vec2 pos,float t) {
    vec2 n=vec2(0.);
    vec2 k=vec2(.16,.99);
    float freq=.34, weight=.005;
    for(int j=0;j<5;j++){
        float w=freq*dot(pos,k)+t*sqrt(freq*9.81);
        n+=weight*k*(cos(w)+.32*cos(2.*w));
        weight*=.79;
        freq*=1.77;
        k=mat2(.86,.51,-.51,.86)*k;
    }
    n.y+=.017*(noise(vec3(pos*vec2(.18,.52),t*.6))-.5);
    return normalize(vec3(n.x,1.,n.y));
}
vec3 outside(vec3 ro,vec3 rd) {
    float entry=rd.y<-.0001 ? (waterY-ro.y)/rd.y : farPlane;
    if(entry>0. && entry<farPlane && ro.z+rd.z*entry<1650.) {
        vec3 p=ro+entry*rd;
        vec3 n=seaNormal(p.xz,clockTime);
        vec3 reflected=reflect(rd,n);
        float fresnel=.021+.979*pow(1.-sat(-dot(n,rd)),5.);
        vec3 skyLight=bayRadiance(p+.008*n,reflected,farPlane);
        return mix(vec3(.003,.021,.038),skyLight,fresnel*.67);
    }
    return bayRadiance(ro,rd,entry>0.?entry:farPlane);
}
