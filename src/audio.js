// Original synthesized sounds. AudioContext is first opened from a user gesture.
export class GameAudio {
  constructor(settings) { this.settings=settings; }
  open() {
    if(!window.AudioContext) return;
    if(!this.context) {
      const ctx=this.context=new AudioContext();
      this.master=ctx.createGain();
      this.master.connect(ctx.destination);
      const buf=this.noise=ctx.createBuffer(1,ctx.sampleRate*2,ctx.sampleRate);
      const channel=buf.getChannelData(0);
      for(let i=0;i<channel.length;i++) channel[i]=Math.random()*2-1;
      const wind=this.src("noise",560),gain=this.wind=ctx.createGain();
      gain.gain.value=0;
      wind.out.connect(gain);gain.connect(this.master);
      wind.node.loop=true;wind.node.start();
    }
    if(this.context.state==="suspended") this.context.resume().catch(()=>{});
    this.volume();
  }
  volume() {
    if(this.master) this.master.gain.setTargetAtTime(
      this.settings.muted?0:this.settings.volume*.005,this.context.currentTime,.022);
  }
  air(amount) {
    if(this.wind) this.wind.gain.setTargetAtTime(amount*.17,this.context.currentTime,.14);
  }
  src(type,hz) {
    const c=this.context;
    if(type==="noise") {
      const node=c.createBufferSource(),out=c.createBiquadFilter();
      node.buffer=this.noise;out.type="lowpass";node.connect(out);out.frequency.value=hz;
      return {node,out};
    }
    const node=c.createOscillator();
    node.frequency.value=hz;node.type=type;
    return {node,out:node};
  }
  tone(type,hz,end,len,vol,delay=0) {
    if(!this.master || !this.settings.volume || this.settings.muted) return;
    const c=this.context,t=c.currentTime+delay;
    const {node,out}=this.src(type,hz);
    const g=c.createGain();
    out.connect(g);g.connect(this.master);
    out.frequency.setValueAtTime(hz,t);
    out.frequency.exponentialRampToValueAtTime(end,t+len);
    g.gain.setValueAtTime(.0001,t);
    g.gain.exponentialRampToValueAtTime(vol,t+.013);
    g.gain.exponentialRampToValueAtTime(.0001,t+len);
    node.start(t);node.stop(t+len+.01);
  }
  play(name,gain=1) {
    const sound=(type,a,b,t,v,delay)=>this.tone(type,a,b,t,v*gain,delay);
    switch(name) {
      case "click": sound("sine",460,280,.1,.18);break;
      case "start": sound("sine",260,650,.24,.24);sound("sine",530,890,.28,.16,.095);break;
      case "fly": sound("noise",120,1480,.72,.42);sound("triangle",100,350,.54,.1);break;
      case "step": sound("noise",320,90,.15,.23);break;
      case "blast": sound("triangle",330,42,.38,.4);sound("noise",3000,240,.46,.31);break;
      case "laser": sound("sawtooth",176,106,.22,.11);sound("sine",560,420,.15,.085);break;
      case "rock": sound("noise",270,3000,1.34,.55);sound("sine",550,71,1.21,.16);break;
      case "wave": sound("sine",211,29,.81,.74);sound("noise",670,95,.93,.77);break;
      case "impact":
        sound("noise",2400,59,.88,1.12);sound("sine",104,29,.86,.68);
        sound("noise",500,78,1.62,1.43,.072);break;
    }
  }
}
