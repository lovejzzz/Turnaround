import os,subprocess,json
from pathlib import Path
from hashlib import sha256
base=Path.home()/"Turnaround Library"
if not base.is_dir() and (Path.home()/"Spotider").is_dir():base=Path.home()/"Spotider" # the name up to 1.55, when it could not be moved
import sys, tempfile, filecmp, shutil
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

def trim(path,start,end):
    """Writes the part from start to end (seconds of sound) to a hidden file beside the song and says where in it the song
    begins. Sound that lost something when it was made is cut without being made again, so to the nearest packet."""
    from uuid import uuid4
    path=path.resolve(strict=True)
    def probe(file,*args):
        return json.loads(subprocess.check_output([tool("ffprobe"),"-v","error","-protocol_whitelist","file",*args,"-of","json",str(file)]))
    def begins(info):return float((info.get("streams") or [{}])[0].get("start_time") or 0)
    info=probe(path,"-select_streams","a:0","-show_entries","stream=codec_name,start_time:format=start_time")
    sound,zero,codec=begins(info),float(info["format"].get("start_time") or 0),info["streams"][0]["codec_name"]
    stream=moving(path)[0] if path.suffix.lower() in films else None
    new=path.with_name(".trim-"+uuid4().hex+path.suffix)
    at,left=sound+start,0.0
    base_=[tool("ffmpeg"),"-nostdin","-loglevel","error","-protocol_whitelist","file,pipe"]
    try:
        if stream is None:
            seek=["-ss",f"{max(0,at-zero):.6f}"] # in an Ogg file a jump lands somewhere before; there it is read from the beginning
            plain=codec.startswith("pcm_") or codec in ("flac","alac")
            subprocess.check_call(base_+(["-i",str(path),*seek] if path.suffix.lower() in (".ogg",".oga",".opus") else [*seek,"-i",str(path)])+["-t",f"{end-start:.6f}","-map","0:a:0","-map_metadata","0","-c:a",codec if plain else "copy",str(new)])
            dress(path,new)
        else: # the picture has to begin with a whole one
            packets=probe(path,"-select_streams",str(stream),"-read_intervals",f"{at:.6f}%+#1","-show_entries","packet=pts_time,flags").get("packets") or [{}]
            key=float(packets[0].get("pts_time") or zero)
            key=key if key<=at else zero
            subprocess.check_call(base_+["-ss",f"{max(0,key-zero):.6f}","-i",str(path),"-t",f"{end+sound-key:.6f}","-map",f"0:{stream}","-map","0:a:0","-map_metadata","0","-c","copy",str(new)])
            pic=probe(new,"-select_streams","v:0","-show_entries","stream=start_time")
            left=max(0,at-key+begins(pic)-begins(probe(new,"-select_streams","a:0","-show_entries","stream=start_time")))
        got=float(probe(new,"-show_entries","format=duration")["format"]["duration"])
        if got<(end-start)*0.8-0.2:raise ValueError("too short")
        for name in ("local.spotider.imported",):
            if subprocess.run(["/usr/bin/xattr","-p",name,str(path)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode==0:
                subprocess.check_call(["/usr/bin/xattr","-w",name,"1",str(new)])
        note(path,new)
        return dict(file=str(new),**{"from":left},length=end-start)
    except BaseException:
        new.unlink(missing_ok=True)
        raise

def dress(old,new):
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
    elif isinstance(a,(FLAC,OggOpus,OggVorbis,MP4)):
        if b.tags is None:b.add_tags()
        b.tags.clear()
        if isinstance(a,MP4):
            for k,v in a.tags.items():b.tags[k]=v
        else:
            for k,v in a.tags:b.tags.append((k,v))
        if isinstance(a,FLAC):
            b.clear_pictures()
            for picture in a.pictures:b.add_picture(picture)
        b.save()

def note(old,new):
    """The downloader knows a song by the size and time of its file."""
    try:name=str(old.relative_to(base.resolve()))
    except ValueError:return
    st=new.stat()
    for memo in (Path.home()/"Library/Caches/local.tianxing.spotdlmac").glob("*.json"):
        try:
            if json.loads(memo.read_text())[0]==name:memo.write_text(json.dumps([name,st.st_size,st.st_mtime_ns]))
        except (OSError,ValueError,LookupError,TypeError):pass

if __name__=="__main__" and sys.argv[1:2]==["--trim"]:
    print(json.dumps(trim(Path(sys.argv[2]),float(sys.argv[3]),float(sys.argv[4]))))
    sys.exit(0)

if __name__=="__main__" and sys.argv[1:2]==["--import"]:
    print(add_file(Path(sys.argv[2])))
    sys.exit(0)

cache=Path.home()/"Library/Caches/local.tianxing.spotdlmac/artwork"
cache.mkdir(exist_ok=True,parents=True)
for path in base.glob("*/*"):
 try:
    if not path.is_file() or path.resolve().parent.parent!=base.resolve() or path.suffix==".part" or path.name.startswith("."):continue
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
        row=dict(name=str(path.relative_to(base)),title=tags.get("title") or path.stem,artist=(tags.get("artist") or group[-1]).replace(";",", "),album=tags.get("album") or group[0],length=float(f.get("duration",0)),date=st.st_birthtime,cover=str(cover) if cover.exists() else "",stamp=stamp)
        meta.write_text(json.dumps(row))
    print(json.dumps(row))
 except Exception:continue
