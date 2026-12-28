    // Fill presentation slots between expensive Wang submissions on lower
    // tier devices. Keep the VM on its owner, consume every fixed tick, and
    // interpolate only continuous values belonging to matching instances.
    private SceneFrame livePrevious,liveMix,liveTarget;
    private int liveRemaining,liveSteps;
    private void resetLiveFrames(){liveTarget=null;livePrevious=null;liveRemaining=0;}
    private SceneFrame interpolateLive(SceneFrame next,float t){
        if(liveMix==null)liveMix=new SceneFrame();
        SceneFrame a=livePrevious,b=next,o=liveMix;
        o.w=b.w;o.h=b.h;o.ratio=b.ratio;o.fit=b.fit;o.tint=b.tint;
        o.offset=b.offset;o.indirect=b.indirect;o.angle=b.angle;
        if(Math.abs(a.angle-b.angle)<1)o.angle=a.angle+(b.angle-a.angle)*t;
        o.cpuNanos=0;o.spriteCount=b.spriteCount;o.liveCount=b.liveCount;
        System.arraycopy(b.poses,0,o.poses,0,68);
        if(b.instances==null){
            for(int i=0;i<68;i++){
                if(i>0 && i<4)continue;
                float x=a.poses[i],y=b.poses[i];
                if(Math.abs(x-y)<1)o.poses[i]=x+(y-x)*t;
            }
        }else{
            o.instances.clear();b.instances.position(0).limit(b.spriteCount*32);o.instances.put(b.instances);b.instances.rewind();
            for(int i=0;i<Math.min(a.spriteCount,b.spriteCount)*32;i+=32){
                if(a.instances.getFloat(i+16)!=b.instances.getFloat(i+16))continue;
                for(int k=i;k<i+8;k+=4){
                    float x=a.instances.getFloat(k),y=b.instances.getFloat(k);
                    if(Math.abs(x-y)<0.05f)o.instances.putFloat(k,x+(y-x)*t);
                }
            }
        }
        o.live.clear();b.live.position(0).limit(b.liveCount*4);o.live.put(b.live);b.live.rewind();
        if(a.liveCount==b.liveCount && b.liveCount>=6){
            if(b.live.getFloat(0)!=-10){
                blendLiveValues(a,b,o,1,b.liveCount,t);
            }else if(a.live.getFloat(4)==b.live.getFloat(4)){
                int count=(int)b.live.getFloat(4),p=2;
                for(int i=0;i<count&&p+16<=b.liveCount;i++){
                    int size=(int)b.live.getFloat((p+15)*4);
                    if(size<6||size+16>b.liveCount-p||size!=a.live.getFloat((p+15)*4))break;
                    if(a.live.getFloat(p*4)==b.live.getFloat(p*4)&&a.live.getFloat((p+1)*4)==b.live.getFloat((p+1)*4)){
                        blendLiveValues(a,b,o,p+6,p+15,t);
                        blendLiveValues(a,b,o,p+17,p+16+size,t);
                    }
                    p+=16+size;
                }
            }
        }
        return o;
    }
    private static void blendLiveValues(SceneFrame a,SceneFrame b,SceneFrame o,int from,int to,float t){
        for(int i=from*4;i<to*4;i+=4){
            float x=a.live.getFloat(i);o.live.putFloat(i,x+(b.live.getFloat(i)-x)*t);
        }
    }
    private void rememberLive(SceneFrame b){
        if(livePrevious==null)livePrevious=new SceneFrame();
        SceneFrame a=livePrevious;
        a.angle=b.angle;a.liveCount=b.liveCount;a.spriteCount=b.spriteCount;
        System.arraycopy(b.poses,0,a.poses,0,68);
        a.live.clear();b.live.position(0).limit(b.liveCount*4);a.live.put(b.live);b.live.rewind();
        if(b.instances!=null){a.instances.clear();b.instances.position(0).limit(b.spriteCount*32);a.instances.put(b.instances);b.instances.rewind();}
    }
