import { makeMaterials } from './materials.js';

const triangle = `#version 300 es
out vec2 uv;
void main(){
    uv = vec2(gl_VertexID == 1 ? 2. : 0.,gl_VertexID == 2 ? 2. : 0.);
    gl_Position = vec4(uv*2.-1.,0.,1.);
}`;
const pixel = `#version 300 es
precision highp float;
in vec2 uv;
uniform sampler2D source;
out vec4 frag;
`;

// A progressively wider scattering kernel in linear light. Clamp the brightest
// samples before filtering so a tiny specular hit doesn't light the entire frame.
const scatter = pixel + `
uniform int first;
void main(){
    vec2 s=1./vec2(textureSize(source,0));
    vec3 sum = texture(source,uv).rgb*4.;
    sum+=texture(source,uv+s*vec2(1.,1.)).rgb;
    sum+=texture(source,uv+s*vec2(1.,-1.)).rgb;
    sum+=texture(source,uv+s*vec2(-1.,1.)).rgb;
    sum+=texture(source,uv+s*vec2(-1.,-1.)).rgb;
    vec3 c=min(vec3(3.),sum*.125);
    if(first==1)c*=smoothstep(.12,.68,max(c.r,max(c.g,c.b)));
    frag=vec4(c,1.);
}`;

const finish = pixel + `
uniform sampler2D glowNear, glowMid, glowFar;
uniform float vignette;
vec3 bloom(sampler2D tex){
    vec2 d=1.3/vec2(textureSize(tex,0));
    return .25*(texture(tex,uv+vec2(d.x,0.)).rgb+texture(tex,uv-vec2(d.x,0.)).rgb+
                texture(tex,uv+vec2(0.,d.y)).rgb+texture(tex,uv-vec2(0.,d.y)).rgb);
}
void main(){
    vec3 c=texture(source,uv).rgb;
    c+=.14*bloom(glowNear)+.18*bloom(glowMid)+.2*bloom(glowFar);
    c*=mix(vec3(.94,1.01,1.085),vec3(1.06,1.,.96),smoothstep(.08,.42,c.r));
    c*=1.-vignette*dot(uv-.5,uv-.5);
    vec3 excess=max(c-.64,0.);
    c=min(c,vec3(.64))+.36*(1.-exp(-excess/.36));
    float grain=fract(52.982*fract(dot(gl_FragCoord.xy,vec2(.06711,.00583))))-.5;
    frag=vec4(sqrt(max(c,vec3(0.)))+grain*.006,1.);
}`;

function program(gl, fragment) {
    const handle = gl.createProgram();
    const shaders = [triangle, fragment].map((code, index) => {
        const shader = gl.createShader(index ? gl.FRAGMENT_SHADER : gl.VERTEX_SHADER);
        gl.shaderSource(shader, code);
        gl.compileShader(shader);
        gl.attachShader(handle, shader);
        return shader;
    });
    gl.linkProgram(handle);
    return () => {
        const ok = gl.getProgramParameter(handle, gl.LINK_STATUS);
        const messages = ok ? '' : shaders.map(s => gl.getShaderInfoLog(s)).join('\n') + gl.getProgramInfoLog(handle);
        shaders.forEach(s => gl.deleteShader(s));
        if (!ok) throw new Error(messages);
        const loc = {};
        for (let i = 0; i < gl.getProgramParameter(handle, gl.ACTIVE_UNIFORMS); i++) {
            const { name } = gl.getActiveUniform(handle, i);
            loc[name] = gl.getUniformLocation(handle, name);
        }
        return { handle, loc };
    };
}

function noiseVolume(gl) {
    const data = new Uint8Array(64 ** 3);
    let state = 2641;
    for (let i = 0; i < data.length; i++) {
        state ^= state << 13;
        state ^= state >>> 17;
        state ^= state << 5;
        data[i] = state & 255;
    }
    const texture = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_3D, texture);
    gl.texParameteri(gl.TEXTURE_3D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texImage3D(gl.TEXTURE_3D, 0, gl.R8, 64, 64, 64, 0, gl.RED, gl.UNSIGNED_BYTE, data);
    return texture;
}

export async function createRenderer(canvas) {
    const gl = canvas.getContext('webgl2', {
        antialias: false, depth: false, stencil: false, alpha: false, powerPreference: 'low-power'
    });
    if (!gl) return null;
    const hdr = !!gl.getExtension('EXT_color_buffer_float');
    const [bay, stage, intro] = await Promise.all(['bay.glsl', 'stage.glsl', 'intro.glsl'].map(async file => {
        const res = await fetch(new URL(file, import.meta.url));
        if (!res.ok) throw new Error(file + ' ' + res.status);
        return res.text();
    }));
    const link = [bay+stage, bay+intro, scatter, finish].map(source => program(gl, source));
    const [trace, overture, down, post] = link.map(complete => complete());
    const turbulence = noiseVolume(gl);
    const subjects = new Map();
    const levels = [];
    const image2D = gl.TEXTURE_2D;
    const fbo = gl.FRAMEBUFFER;
    gl.disable(gl.DEPTH_TEST);
    gl.disable(gl.BLEND);
    gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);

    function texture(mode) {
        const tex = gl.createTexture();
        gl.bindTexture(image2D, tex);
        gl.texParameteri(image2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        gl.texParameteri(image2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
        gl.texParameteri(image2D, gl.TEXTURE_MIN_FILTER, mode);
        gl.texParameteri(image2D, gl.TEXTURE_MAG_FILTER, mode === gl.NEAREST ? mode : gl.LINEAR);
        return tex;
    }

    function prepare(index, image) {
        if (subjects.has(index)) return;
        const art = texture(gl.LINEAR_MIPMAP_LINEAR);
        gl.texImage2D(image2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
        gl.generateMipmap(image2D);
        const surface = texture(gl.NEAREST);
        gl.texImage2D(image2D, 0, gl.R8UI, 1672, 941, 0, gl.RED_INTEGER, gl.UNSIGNED_BYTE, makeMaterials(index));
        subjects.set(index, { art, surface });
        // Bound GPU memory. Returning to a discarded scene reuses the browser image cache.
        if (subjects.size > 2) {
            const oldest = subjects.keys().next().value;
            const { art, surface } = subjects.get(oldest);
            gl.deleteTexture(art);
            gl.deleteTexture(surface);
            subjects.delete(oldest);
        }
    }

    function resize(w, h) {
        if (levels.length && canvas.width === w && canvas.height === h) return;
        canvas.width = w;
        canvas.height = h;
        for (const { frame, tex } of levels) {
            gl.deleteTexture(tex);
            gl.deleteFramebuffer(frame);
        }
        levels.length = 0;
        for (let i = 0; i < 6; i++) {
            const tex = texture(gl.LINEAR);
            const frame = gl.createFramebuffer();
            gl.texImage2D(image2D, 0, hdr ? gl.RGBA16F : gl.RGBA8, w, h, 0, gl.RGBA, hdr ? gl.HALF_FLOAT : gl.UNSIGNED_BYTE, null);
            gl.bindFramebuffer(fbo, frame);
            gl.framebufferTexture2D(fbo, gl.COLOR_ATTACHMENT0, image2D, tex, 0);
            if (gl.checkFramebufferStatus(fbo) !== gl.FRAMEBUFFER_COMPLETE) throw new Error('Incomplete light buffer');
            levels.push({ frame, tex, w, h });
            w = Math.max(1, w >> 1);
            h = Math.max(1, h >> 1);
        }
    }

    function target(pass, level) {
        gl.useProgram(pass.handle);
        gl.bindFramebuffer(fbo, level?.frame || null);
        gl.viewport(0, 0, level?.w || canvas.width, level?.h || canvas.height);
    }
    function bind(location, slot, tex, kind = image2D) {
        gl.activeTexture(gl.TEXTURE0 + slot);
        gl.bindTexture(kind, tex);
        gl.uniform1i(location, slot);
    }
    function draw({ index, image, width, height, crop, time, look, dolly, cue }) {
        if (index >= 0) prepare(index, image);
        resize(width,height);
        const pass = index < 0 ? overture : trace;
        target(pass, levels[0]);
        const u = pass.loc;
        if (index < 0) {
            gl.uniform1f(u.aspect, width/height);
        } else {
            const subject = subjects.get(index);
            bind(u.plate, 0, subject.art);
            bind(u.materials, 1, subject.surface);
            gl.uniform4fv(u.crop,crop);
            gl.uniform1f(u.dolly,dolly);
        }
        bind(u.turbulence, 2, turbulence, gl.TEXTURE_3D);
        gl.uniform1i(u.shot,index);
        gl.uniform1f(u.clockTime,time);
        gl.uniform1f(u.cue,cue);
        gl.uniform2fv(u.look,look);
        gl.drawArrays(gl.TRIANGLES,0,3);
        for (let i=1;i<levels.length;i++) {
            target(down,levels[i]);
            bind(down.loc.source,0,levels[i-1].tex);
            gl.uniform1i(down.loc.first, i===1?1:0);
            gl.drawArrays(gl.TRIANGLES,0,3);
        }
        target(post);
        bind(post.loc.source,0,levels[0].tex);
        bind(post.loc.glowNear,1,levels[2].tex);
        bind(post.loc.glowMid,2,levels[4].tex);
        bind(post.loc.glowFar,3,levels[5].tex);
        gl.uniform1f(post.loc.vignette,.19);
        gl.drawArrays(gl.TRIANGLES,0,3);
    }
    return { draw, hdr };
}
