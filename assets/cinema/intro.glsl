// A fully geometric version of the site's smiling computer. Everything here,
// including the image in the lake, is evaluated with rays. No image texture.
uniform float aspect;
const vec3 screenLight=vec3(.034,1.,.75);
const vec3 blueHour=vec3(.064,.165,.35);
float boxSDF(vec3 p,vec3 halfSize,float r) {
    vec3 q=abs(p)-halfSize+r;
    return length(max(q,0.))+min(0.,max(q.x,max(q.y,q.z)))-r;
}
float body(vec3 p) {
    vec3 local=p-vec3(0.,.977,.02);
    float back=boxSDF(local,vec3(.709-max(0.,p.z)*.078,.77,.58),.085);
    float face=boxSDF(local+vec3(0.,0.,.506),vec3(.744,.788,.144),.065);
    float monitor=boxSDF(p-vec3(0.,1.123,-.599),vec3(.596,.463,.093),.083);
    float slot=boxSDF(p-vec3(.324,.42,-.607),vec3(.223,.052,.055),.018);
    float foot=boxSDF(p-vec3(0.,.108,.015),vec3(.643,.113,.46),.044);
    return min(foot,min(back,max(max(face,-monitor),-slot)));
}
vec3 bodyNormal(vec3 p) {
    const vec2 e=vec2(.0007,0.);
    return normalize(vec3(body(p+e.xyy)-body(p-e.xyy),
                          body(p+e.yxy)-body(p-e.yxy),
                          body(p+e.yyx)-body(p-e.yyx)));
}
float bodyDistance(vec3 ro,vec3 rd,float limit) {
    vec2 chord=sphereSpan(ro,rd,vec3(0.,.9,0.),1.31);
    if(chord.y<.0 || chord.x>limit)return farPlane;
    float t=max(.002,chord.x);
    for(int i=0;i<54;i++){
        if(t>min(limit,chord.y))break;
        float d=body(ro+t*rd);
        if(d<.00036)return t;
        t+=d*.91;
    }
    return farPlane;
}
float shadow(vec3 ro,vec3 rd) {
    float d=.005;
    float light=1.;
    for(int i=0;i<15;i++){
        float s=body(ro+rd*d);
        light=min(light,12.*s/d);
        if(light<.001||d>1.9)break;
        d+=max(.003,s);
    }
    return sat(light);
}
float rounded(vec2 p,vec2 extent,float radius) {
    vec2 e=abs(p)-extent+radius;
    return length(max(e,0.))+min(0.,max(e.x,e.y))-radius;
}
float smile(vec2 p) {
    vec2 q=vec2(abs(p.x),p.y);
    float blink=smoothstep(.93,1.,cos(clockTime*1.59));
    float eyes=rounded(q-vec2(.206,.1),vec2(.052,.058-blink*.045),.005);
    float mouth=rounded(p-vec2(0.,-.13),vec2(.097,.027),.003);
    float cheeks=rounded(q-vec2(.121,-.078),vec2(.027),.004);
    return min(eyes,min(mouth,cheeks));
}
vec3 caseShading(vec3 hit, vec3 rd) {
    vec3 n=bodyNormal(hit);
    vec3 key=normalize(vec3(-.72,1.,-.59));
    vec3 rim=normalize(vec3(.87,.67,.4));
    vec3 fill=normalize(vec3(.21,.17,-1.));
    float occlusion=.64+.36*sat(body(hit+n*.083)/.083);
    float keyPower=sat(dot(n,key))*shadow(hit+n*.002,key);
    float rimPower=sat(dot(n,rim))*shadow(hit+n*.002,rim);
    vec3 r=reflect(rd,n);
    vec3 color=vec3(.97,.825,.634);
    vec3 emission=vec3(0.);
    float rough=.33;
    float grit=noise(hit*535.)-.5;
    if(hit.y<.21){
        color=vec3(.112,.073,.25);
        if(hit.y<.045)color*=.29;
    }else if(hit.z>-.341) {
        color=vec3(.51,.45,.46);
        color*=1.-.68*(1.-smoothstep(.001,.009,abs(hit.z-.28)));
        if(abs(hit.x)>.61 && hit.z>-.25 && hit.z<.46){
            float vents=smoothstep(.23,.46,abs(fract(hit.z*16.)-.5));
            color*=1.-.96*vents*smoothstep(.0,.017,.22-abs(hit.y-1.27));
            color*=1.-.72*vents*smoothstep(.0,.014,.049-abs(hit.y-.425));
        }
    }else if(hit.z>-.607 && hit.y>.606 && abs(hit.x)<.61 && hit.y<1.62) {
        vec2 q=hit.xy-vec2(0.,1.123);
        color=vec3(.017,.015,.038);
        if(rounded(q,vec2(.548,.417),.091)<0. && hit.z>-.565) {
            rough=.112;
            // A slightly convex CRT with a separate reflective coating.
            n=normalize(vec3(q*.54,-1.));
            r=reflect(rd,n);
            vec2 pixel=q*(1.+dot(q,q)*.12);
            float d=smile(pixel);
            float raster=.95+.05*cos(hit.y*860.);
            float boot=smoothstep(.2,.56,clockTime);
            emission=(.29*exp(-13.*max(0.,d))+2.15*(1.-smoothstep(-.001,.003,d)))*screenLight*raster*boot;
            emission+=vec3(.003,.009,.036);
            float glare=pow(sat(dot(r,normalize(vec3(.69,.35,-1.)))),17.);
            emission+=ice*.2*glare;
        }
    }else if(hit.z>-.609 && abs(hit.x-.324)<.236 && abs(hit.y-.42)<.058) {
        color=vec3(.055,.005,.002);
        emission=vec3(.98,.068,.023)*(.56+.34*sin(3.5*clockTime));
    }else if(hit.z<-.59) {
        vec2 inset=hit.xy-vec2(0.,1.123);
        float contour=abs(rounded(inset,vec2(.628,.494),.107));
        color*=.99-.55*(1.-smoothstep(.0012,.005,contour));
        vec2 dots=(hit.xy-vec2(-.37,.412))*42.;
        if(abs(dots.x)<6. && abs(dots.y)<1.8)
            color*=1.-.85*(1.-smoothstep(.11,.305,length(fract(dots)-.5)));
    }
    color*=1.+.054*grit;
    vec3 reflected=blueHour*(.31+.49*sat(r.y));
    if(r.y<-.02) {
        vec3 floorPoint=hit-r*(hit.y/r.y);
        vec3 nr=seaNormal(floorPoint.xz*9.,clockTime);
        reflected+=ice*.14*sat(dot(nr,reflect(r,vec3(0.,1.,0.))));
    }
    float spec=phase(r,key,1./sq(rough))+.3*phase(r,rim,128.);
    float f=.04+.96*pow(1.-sat(dot(n,-rd)),5.);
    vec3 diffuse=vec3(.045,.067,.15)+vec3(1.23,.79,.47)*keyPower+vec3(.21,.52,1.3)*rimPower;
    diffuse+=vec3(.088,.15,.19)*sat(dot(n,fill));
    diffuse+=sparkColor*flash*sat(dot(n,normalize(burst-hit)))*.52;
    diffuse*=.72+.28*smoothstep(0.,.45,hit.y);
    return (color*diffuse+reflected*f+.23*spec)*occlusion+emission;
}
void main(){
    float t=clockTime;
    waterY=0.;
    float travel=smoothstep(.28,8.6,t);
    float phi=mix(.71,-.33,travel)+look.x*.14;
    float distance=mix(6.15,4.55,travel)+max(0.,1.19-aspect)*2.9;
    vec3 ro=vec3(sin(phi)*distance,1.21+.33*sin(travel*3.7)+look.y*.16,-cos(phi)*distance);
    vec3 forward=normalize(vec3(0.,.66,0.)-ro);
    vec3 right=normalize(cross(vec3(0.,1.,0.),forward));
    vec3 up=cross(forward,right);
    vec2 film=(2.*uv-1.)*vec2(aspect,1.);
    vec3 rd=normalize(2.43*forward+film.x*right+film.y*up);
    // A firework on each side of the bay as the camera orbits the computer.
    float act=step(4.,t);
    age=t-(act<.5?1.6:5.52);
    if(cue>=0. && cue<6.3)age=cue-1.22;
    seed=34.+act;
    burst=act<.5 ? vec3(-912.,175.,925.) : vec3(478.,158.,1158.);
    if(cue>=0. && cue<6.3)burst=ro+forward*1300.+up*290.+right*(act<.5?-320.:320.);
    sparkColor=act<.5 ? vec3(1.,.46,.12) : vec3(.12,.72,1.);
    flash=exp(-max(age,0.)*3.5)*smoothstep(-.06,.065,age);
    float lake=rd.y<-.0001 ? -ro.y/rd.y : farPlane;
    float solid=bodyDistance(ro,rd,lake);
    vec3 col;
    if(solid<farPlane) {
        col=caseShading(ro+solid*rd,rd);
    } else {
        bool water=lake>0. && lake<1500.;
        vec3 origin=ro;
        vec3 ray=rd;
        vec3 n=vec3(0.,1.,0.);
        if(water){
            origin=ro+rd*lake;
            n=seaNormal(origin.xz*vec2(13.,9.),t);
            float radius=length(origin.xz);
            float wave=sin(radius*31.-t*3.65)*.021*exp(-max(radius-1.,0.)*.73);
            n=normalize(n+vec3(origin.x,0.,origin.z)*(wave/max(.1,radius)));
            ray=reflect(rd,n);
        }
        float reflected=water ? bodyDistance(origin+.0002*n,ray,farPlane) : farPlane;
        if(reflected<farPlane)col=caseShading(origin+ray*reflected,ray);
        else col=bayRadiance(origin,ray,farPlane);
        if(water){
            float f=.23+.77*pow(1.-sat(dot(n,-rd)),5.);
            float distanceToBase=length(max(abs(origin.xz)-vec2(.67,.53),0.));
            vec3 scatter=vec3(.003,.021,.039);
            scatter+=screenLight*.079*exp(-distanceToBase*2.8);
            col=mix(scatter,col,f)*(.48+.52*smoothstep(.0,.36,distanceToBase));
            col+=vec3(.036,.09,.16)*pow(sat(dot(ray,normalize(vec3(-.78,.29,1.)))),20.);
        }
    }
    frag=vec4(clamp(col,vec3(0.),vec3(12.)),1.);
}
