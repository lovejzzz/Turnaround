import os,subprocess,json
from pathlib import Path
from hashlib import sha256
base=Path.home()/"Turnaround Library"
if not base.is_dir() and (Path.home()/"Spotider").is_dir():base=Path.home()/"Spotider" # the name up to 1.55, when it could not be moved
import sys, tempfile, filecmp, shutil, signal
packed=Path(__file__).resolve().parent/"tools/bin" # there in the copy from a disk image
def tool(name):return str((packed if packed.is_dir() else Path("/opt/homebrew/bin"))/name)

def tags_of(info):
    """OGG and OPUS keep their tags with the sound, all others with the file."""
    f=info.get("format",{})
    found=dict((info.get("streams") or [{}])[0].get("tags",{})) if "ogg" in f.get("format_name","") else {}
    found.update(f.get("tags",{}))
    return {k.lower():v for k,v in found.items()}

def add_file(source):
    source=source.resolve(strict=True)
    if source.parent.parent==base.resolve():
        return source
    info=json.loads(subprocess.check_output([tool("ffprobe"),"-v","error","-select_streams","a:0","-show_entries","stream=index:stream_tags:format=format_name:format_tags","-of","json",str(source)]))
    if not info.get("streams"):
        raise ValueError("No audio")
    tags=tags_of(info)
    def safe(value,fallback):
        text="".join(c if c.isprintable() and c not in "/:" else "-" for c in value).strip(" .")
        return text.encode()[:112].decode(errors="ignore") or fallback
    album=safe(tags.get("album",""),"Imports")
    artist=safe(tags.get("album_artist") or tags.get("artist",""),"Unknown Artist")
    dest=base/(album+" + "+artist)
    dest.mkdir(parents=True,exist_ok=True)
    if dest.is_symlink() or dest.resolve().parent!=base.resolve():
        raise ValueError("Invalid library folder")
    with tempfile.NamedTemporaryFile(dir=dest,suffix=".part") as stage:
        with source.open("rb") as src:
            shutil.copyfileobj(src,stage)
        stage.flush()
        subprocess.check_call(["/usr/bin/xattr","-w","local.spotider.imported","1",stage.name])
        index=1
        while True:
            tail=("" if index==1 else f" ({index})")+source.suffix
            target=dest/(source.stem.encode()[:255-len(tail.encode())].decode(errors="ignore")+tail)
            try:
                os.link(stage.name,target)
                return target
            except FileExistsError:
                if not target.is_symlink() and target.is_file() and filecmp.cmp(stage.name,target,shallow=False):
                    return target
                index+=1

films=(".mp4",".mov",".m4v",".mkv",".webm",".3gp")
def moving(path):
    """Number of the moving picture in a file; covers do not count."""
    info=json.loads(subprocess.check_output([tool("ffprobe"),"-v","error","-protocol_whitelist","file","-select_streams","v","-show_entries","stream=index:stream_disposition=attached_pic:format=duration","-of","json",str(path)]))
    found=[s["index"] for s in info.get("streams",[]) if not s.get("disposition",{}).get("attached_pic")]
    return (found[0],float(info.get("format",{}).get("duration") or 0)) if found else (None,0)

def still(path,stream,length,size):
    """A picture from inside a video. It often begins in the dark or with a title: look at a few places, take the first good one."""
    def grab(at,args):
        return subprocess.run([tool("ffmpeg"),"-nostdin","-loglevel","error","-protocol_whitelist","file,pipe","-ss",f"{at:.3f}","-i",str(path),"-map",f"0:{stream}","-frames:v","1",*args,"pipe:1"],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL).stdout
    best=(-1,0)
    for part in (0.12,0.3,0.5,0.7,0.03):
        dots=sorted(grab(length*part,["-vf","scale=48:27","-f","rawvideo","-pix_fmt","gray"]))
        if not dots:continue
        light=sum(dots)/len(dots)
        range_=dots[len(dots)*9//10]-dots[len(dots)//10]
        score=min(light,60)+min(range_,90)
        if score>best[0]:best=(score,length*part)
        if light>=38 and range_>=60:break
    return grab(best[1],["-vf",f"scale={size}:-2","-f","image2pipe","-c:v","png"])

if __name__=="__main__" and sys.argv[1:2]==["--still"]:
    stream,length=moving(sys.argv[2])
    if stream is None:
        sys.stdout.buffer.write(subprocess.run([tool("ffmpeg"),"-nostdin","-loglevel","error","-protocol_whitelist","file,pipe","-i",sys.argv[2],"-map","0:v:0","-frames:v","1","-vf","scale=480:-1","-f","image2pipe","-c:v","png","pipe:1"],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL).stdout)
    else:
        sys.stdout.buffer.write(still(sys.argv[2],stream,length,960))
    sys.exit(0)

def stop(*_):raise SystemExit(1) # asked to stop: what was begun is cleared away
def probe(file,*args):
    return json.loads(subprocess.check_output([tool("ffprobe"),"-v","error","-protocol_whitelist","file",*args,"-of","json",str(file)]))
def begins(info):return float((info.get("streams") or [{}])[0].get("start_time") or 0)
def retitled(path,label):
    """The title of a song that is saved beside the one it was made from. None if it has none, then the name of the file counts."""
    import re
    title=tags_of(probe(path,"-select_streams","a:0","-show_entries","stream=index:stream_tags:format=format_name:format_tags")).get("title")
    return re.sub(r" \(Edit(?: \d+)?\)$","",title)+" "+label if title and label else None
def carry(path,new):
    if subprocess.run(["/usr/bin/xattr","-p","local.spotider.imported",str(path)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode==0:
        subprocess.check_call(["/usr/bin/xattr","-w","local.spotider.imported","1",str(new)])

def trim(path,start,end,label=None):
    """Writes the part from start to end (seconds of sound) to a hidden file beside the song and says where in it the song
    begins. Sound that lost something when it was made is cut without being made again, so to the nearest packet."""
    from uuid import uuid4
    path=path.resolve(strict=True)
    info=probe(path,"-select_streams","a:0","-show_entries","stream=codec_name,start_time:format=start_time")
    sound,zero,codec=begins(info),float(info["format"].get("start_time") or 0),info["streams"][0]["codec_name"]
    stream=moving(path)[0] if path.suffix.lower() in films else None
    new=path.with_name(".trim-"+uuid4().hex+path.suffix)
    at,left=sound+start,0.0
    title=retitled(path,label);named=["-metadata","title="+title] if title else []
    base_=[tool("ffmpeg"),"-nostdin","-loglevel","error","-protocol_whitelist","file,pipe"]
    try:
        if stream is None:
            seek=["-ss",f"{max(0,at-zero):.6f}"] # in an Ogg file a jump lands somewhere before; there it is read from the beginning
            plain=codec.startswith("pcm_") or codec in ("flac","alac")
            subprocess.check_call(base_+(["-i",str(path),*seek] if path.suffix.lower() in (".ogg",".oga",".opus") else [*seek,"-i",str(path)])+["-t",f"{end-start:.6f}","-map","0:a:0","-map_metadata","0",*named,"-c:a",codec if plain else "copy",str(new)])
            dress(path,new,title)
        else: # the picture has to begin with a whole one
            packets=probe(path,"-select_streams",str(stream),"-read_intervals",f"{at:.6f}%+#1","-show_entries","packet=pts_time,flags").get("packets") or [{}]
            key=float(packets[0].get("pts_time") or zero)
            key=key if key<=at else zero
            subprocess.check_call(base_+["-ss",f"{max(0,key-zero):.6f}","-i",str(path),"-t",f"{end+sound-key:.6f}","-map",f"0:{stream}","-map","0:a:0","-map_metadata","0",*named,"-c","copy",str(new)])
            pic=probe(new,"-select_streams","v:0","-show_entries","stream=start_time")
            left=max(0,at-key+begins(pic)-begins(probe(new,"-select_streams","a:0","-show_entries","stream=start_time")))
        got=float(probe(new,"-show_entries","format=duration")["format"]["duration"])
        if got<(end-start)*0.8-0.2:raise ValueError("too short")
        carry(path,new)
        if not label:note(path,new)
        return dict(file=str(new),**{"from":left},length=end-start)
    except BaseException:
        new.unlink(missing_ok=True)
        raise

def make(path,sound,pieces,suffix,label=None):
    """Writes a song that was put together from several pieces to a hidden file beside the old one. `sound` is the finished
    sound, exactly as it is heard; the picture of a video is put together here. A piece written backwards is a gap: it stays
    black. Everything keeps the kind it had."""
    from uuid import uuid4
    path=path.resolve(strict=True)
    info=probe(path,"-select_streams","a:0","-show_entries","stream=codec_name,start_time,bit_rate,sample_fmt,bits_per_raw_sample,bits_per_sample,channels:format=start_time,bit_rate,duration")
    a,f=info["streams"][0],info["format"]
    stream=moving(path)[0] if path.suffix.lower() in films else None
    def number(v):
        try:return float(v)
        except (TypeError,ValueError):return 0.0
    codec,wide=a["codec_name"],int(a.get("channels") or 2)
    rate=number(a.get("bit_rate")) or (number(f.get("bit_rate")) if stream is None else 0)
    if codec in ("flac","alac"):
        deep=max(number(a.get("bits_per_raw_sample")),0 if a.get("sample_fmt","").startswith("s16") else 24)>16
        kind=["-c:a",codec,"-sample_fmt",("s32" if deep else "s16")+("p" if codec=="alac" else "")]+(["-bits_per_raw_sample","24"] if deep else [])
    elif codec=="mp3": # made again once, so rather a little better than it was
        kind=["-c:a","libmp3lame","-b:a",str(next((k for k in (128,160,192,224,256,320) if k*1000>=max(rate-1500,wide*96000)),320))+"k"]
    elif codec in ("aac","vorbis"):kind=["-c:a",dict(aac="aac_at",vorbis="libvorbis")[codec],"-b:a",str(int(max(min(rate,wide*160000),wide*96000)))]
    elif codec=="opus":kind=["-c:a","libopus","-b:a",str(int(max(min(rate,wide*160000),wide*80000)))]
    else:kind=["-c:a",codec] # what is written exactly as it is
    new=path.with_name(".trim-"+uuid4().hex+suffix)
    base_=[tool("ffmpeg"),"-nostdin","-loglevel","error","-protocol_whitelist","file,pipe"]
    title=retitled(path,label);named=["-metadata","title="+title] if title else []
    total=sum(abs(b-a) for a,b in pieces)
    try:
        if stream is None:
            subprocess.check_call(base_+["-i",str(sound),"-i",str(path),"-map","0:a:0","-map_metadata","1",*named,*kind,str(new)])
            dress(path,new,title)
        else:
            v=probe(path,"-select_streams",str(stream),"-show_entries","stream=codec_name,bit_rate,pix_fmt")["streams"][0]
            shift=begins(info)-number(f.get("start_time"))
            was=number(v.get("bit_rate")) or max(0,number(f.get("bit_rate"))-(rate or 160000))
            pace=str(int(min(60e6,max(1.2e6,was*(1.3 if v["codec_name"] in ("h264","hevc") else 2.2)))))
            ten="10" in v.get("pix_fmt","")
            look=["-c:v","hevc_videotoolbox","-profile:v","main10","-pix_fmt","p010le","-tag:v","hvc1"] if ten else ["-c:v","h264_videotoolbox","-pix_fmt","yuv420p"]
            with tempfile.TemporaryDirectory(prefix="Turnaround-") as room:
                lines=[]
                for i,(from_,to) in enumerate(pieces):
                    dark=["-vf","drawbox=color=black:t=fill"] if to<from_ else []
                    from_,to=min(from_,to),max(from_,to)
                    part=Path(room)/f"{i}.mp4"
                    subprocess.check_call(base_+["-ss",f"{max(0,shift+from_):.6f}","-i",str(path),"-t",f"{to-from_:.6f}","-map",f"0:{stream}","-an","-sn","-dn","-fps_mode","passthrough",*dark,*look,"-b:v",pace,"-bf","0","-allow_sw","1","-video_track_timescale","90000","-map_metadata","-1",str(part)])
                    # where the picture is over before the sound there is nothing to put in
                    if probe(part,"-show_entries","stream=index").get("streams"):lines.append(f"file '{part.name}'\ninpoint 0\nduration {to-from_:.6f}\n")
                    elif lines:lines[-1]=lines[-1].rsplit("duration ",1)[0]+f"duration {float(lines[-1].rsplit('duration ',1)[1])+to-from_:.6f}\n"
                    else:raise ValueError("no picture at the beginning")
                (Path(room)/"list.txt").write_text("".join(lines))
                subprocess.check_call(base_+["-copyts","-f","concat","-safe","0","-i",str(Path(room)/"list.txt"),"-i",str(sound),"-i",str(path),"-map","0:v:0","-map","1:a:0","-map_metadata","2:g","-map_chapters","-1",*named,"-c:v","copy",*(["-tag:v","hvc1"] if ten and suffix.lower() in (".mp4",".mov",".m4v") else []),*kind,str(new)])
        got=float(probe(new,"-show_entries","format=duration")["format"]["duration"])
        if abs(got-total)>0.5+total*0.002:raise ValueError("wrong length")
        carry(path,new)
        if not label:note(path,new)
        return dict(file=str(new),**{"from":0},length=total)
    except BaseException:
        new.unlink(missing_ok=True)
        raise

def dress(old,new,title=None):
    """Title, artist, words and cover, exactly as they were."""
    from mutagen import File
    from mutagen.id3 import ID3
    from mutagen.flac import FLAC
    from mutagen.mp4 import MP4
    from mutagen.oggopus import OggOpus
    from mutagen.oggvorbis import OggVorbis
    a,b=File(old),File(new)
    if a is None or a.tags is None or type(a) is not type(b):return
    if old.suffix.lower()==".mp3" and isinstance(a.tags,ID3):
        a.tags.delall("TLEN")
        if a.tags.version[1]==3:a.tags.update_to_v23();a.tags.save(new,v2_version=3)
        else:a.tags.save(new)
        if title:
            from mutagen.id3 import TIT2
            t=ID3(new);t.setall("TIT2",[TIT2(encoding=1,text=title)]);t.save(new,v2_version=3 if a.tags.version[1]==3 else 4)
    elif isinstance(a,(FLAC,OggOpus,OggVorbis,MP4)):
        if b.tags is None:b.add_tags()
        b.tags.clear()
        if isinstance(a,MP4):
            for k,v in a.tags.items():b.tags[k]=v
        else:
            for k,v in a.tags:b.tags.append((k,v))
        if title:b.tags["\xa9nam" if isinstance(a,MP4) else "title"]=[title]
        if isinstance(a,FLAC):
            b.clear_pictures()
            for picture in a.pictures:b.add_picture(picture)
        b.save()
    elif isinstance(a.tags,ID3) and old.suffix.lower() in (".wav",".wave",".aif",".aiff",".aifc"):
        if b.tags is None:b.add_tags()
        b.tags.clear()
        for frame in a.tags.values():b.tags.add(frame)
        b.tags.delall("TLEN")
        if title:
            from mutagen.id3 import TIT2
            b.tags.setall("TIT2",[TIT2(encoding=1,text=title)])
        b.save()

def note(old,new):
    """The downloader knows a song by the size and time of its file."""
    name=str(old.relative_to(base.resolve())) if old.is_relative_to(base.resolve()) else str(old)
    st=new.stat()
    for memo in (Path.home()/"Library/Caches/local.tianxing.spotdlmac").glob("*.json"):
        try:
            if json.loads(memo.read_text())[0]==name:memo.write_text(json.dumps([name,st.st_size,st.st_mtime_ns]))
        except (OSError,ValueError,LookupError,TypeError):pass

if __name__=="__main__" and sys.argv[1:2]==["--trim"]:
    signal.signal(signal.SIGTERM,stop)
    print(json.dumps(trim(Path(sys.argv[2]),float(sys.argv[3]),float(sys.argv[4]),*sys.argv[5:6])))
    sys.exit(0)

if __name__=="__main__" and sys.argv[1:2]==["--make"]: # song, sound, "from,to,from,to…", ending of the name, label
    signal.signal(signal.SIGTERM,stop)
    spots=[float(x) for x in sys.argv[4].split(",")]
    print(json.dumps(make(Path(sys.argv[2]),Path(sys.argv[3]),list(zip(spots[::2],spots[1::2])),sys.argv[5],*sys.argv[6:7])))
    sys.exit(0)

if __name__=="__main__" and sys.argv[1:2]==["--import"]: # file, folder of the library
    if sys.argv[3:]:base=Path(sys.argv[3])
    print(add_file(Path(sys.argv[2])))
    sys.exit(0)

cache=Path.home()/"Library/Caches/local.tianxing.spotdlmac/artwork"
cache.mkdir(exist_ok=True,parents=True)
roots=list(dict.fromkeys([base,*map(Path,sys.argv[2:] if sys.argv[1:2]==["--list"] else [])])) # the standard folder, and others that downloads went to
for root,path in ((r,p) for r in roots for p in r.glob("*/*")):
 try:
    if not path.is_file() or path.resolve().parent.parent!=root.resolve() or path.suffix==".part" or path.name.startswith("."):continue
    if path.suffix.lower() not in (".flac",".wav",".mp3",".m4a",".ogg",".opus",".aac",".weba",".aiff",*films) and subprocess.run(["/usr/bin/xattr","-p","local.spotider.imported",path],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode!=0:continue
    st=path.stat()
    key=sha256(str(path).encode()).hexdigest()[:20]
    meta=cache/(key+".json")
    cover=cache/(key+".png")
    stamp=str(st.st_mtime_ns)+"-"+str(st.st_size)+("-still" if path.suffix.lower() in films else "-tags" if path.suffix.lower() in (".ogg",".oga",".opus") else "")
    row=json.loads(meta.read_text()) if meta.exists() else {}
    if row.get("stamp")!=stamp:
        f=json.loads(subprocess.check_output([tool("ffprobe"),"-v","error","-select_streams","a:0","-show_entries","stream=index:stream_tags:format","-of","json",str(path)]))
        if not f.get("streams"):continue
        tags=tags_of(f)
        f=f["format"]
        group=path.parent.name.split(" + ")
        if cover.exists():cover.unlink()
        stream,length=moving(path) if path.suffix.lower() in films else (None,0)
        if stream is not None:
            picture=still(path,stream,length,512)
            if picture:cover.write_bytes(picture)
        else:
            subprocess.run([tool("ffmpeg"),"-nostdin","-loglevel","error","-i",str(path),"-map","0:v:0","-frames:v","1","-vf","scale=512:-1",str(cover)],stderr=subprocess.DEVNULL)
        row=dict(name=str(path.relative_to(base)) if root==base else str(path),title=tags.get("title") or path.stem,artist=(tags.get("artist") or group[-1]).replace(";",", "),album=tags.get("album") or group[0],length=float(f.get("duration",0)),date=st.st_birthtime,cover=str(cover) if cover.exists() else "",stamp=stamp)
        meta.write_text(json.dumps(row))
    print(json.dumps(row))
 except Exception:continue
