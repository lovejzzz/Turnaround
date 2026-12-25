"""SpotDL 4.6 CLI with native progress and file events."""
import json,sys
from pathlib import Path
sys.dont_write_bytecode=True # nothing may be written into the app
sys.path.insert(0,str(Path(__file__).resolve().parent));import fresh;sys.path.pop(0);fresh.use()
sys.dont_write_bytecode=False
from spotdl.download.progress_handler import SongTracker
from spotdl.console import console_entry_point
from spotdl.download.downloader import Downloader
update=SongTracker.update
hook=SongTracker.yt_dlp_progress_hook
download=Downloader.async_search_and_download
def report(msg):
    print('@stage '+msg,flush=True)
def stage(self,message=''):
    label={'Searching for song':'Finding a match…','Getting audio meta':'Connecting to the source…','Converting':'Converting…','Embedding metadata':'Adding cover and tags…'}.get(message)
    if label: report(label)
    return update(self,message)
def progress(self,data):
    size=data.get('total_bytes') or data.get('total_bytes_estimate')
    if data.get('status')=='downloading' and size:
        pct=min(100,int(100*(data.get('downloaded_bytes') or 0)/size))
        if pct!=getattr(self,'last_pct',None):
            self.last_pct=pct
            report('Downloading '+str(pct)+'%')
    return hook(self,data)
async def result(self,*args,**kwargs):
    song,path=await download(self,*args,**kwargs)
    if path: print('@file '+json.dumps([song.url,str(path)]),flush=True)
    else: print('@failed',flush=True)
    return song,path
SongTracker.update=stage
SongTracker.yt_dlp_progress_hook=progress
Downloader.async_search_and_download=result
# Show the wait reported by yt-dlp without changing its timing.
import re,time
from yt_dlp.downloader.common import FileDownloader
display=FileDownloader.to_screen
def show(self,msg,*args,**kwargs):
    match=re.search(r'Sleeping ([0-9.]+) seconds',str(msg))
    if match:report('WAIT '+str(time.time()+float(match[1])))
    return display(self,msg,*args,**kwargs)
FileDownloader.to_screen=show
console_entry_point()
