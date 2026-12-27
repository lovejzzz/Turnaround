import AppKit

extension Notification.Name{static let newFolder=Notification.Name("Turnaround.newFolder")}
/// Where downloads go. It can be changed; songs that are already there stay in their folder and in the library.
var folder:URL{UserDefaults.standard.string(forKey:Places.key).map{URL(fileURLWithPath:$0,isDirectory:true)} ?? homeFolder}
enum Places{
 static let key="downloadFolder"
 private static let list="libraryFolders",name="Turnaround Library"
 struct Trouble:LocalizedError{let errorDescription:String?}
 /// The folders besides the standard one that downloads have gone to.
 static var others:[URL]{(UserDefaults.standard.stringArray(forKey:list) ?? []).map{URL(fileURLWithPath:$0,isDirectory:true)}}
 static var all:[URL]{[homeFolder]+others}
 private static func plain(_ url:URL)->String{url.standardizedFileURL.resolvingSymlinksInPath().path}
 /// A song is known by its place in the standard folder, one in another folder by its whole path. So it keeps its star
 /// and everything else when the folder for downloads changes. The Python scripts write names in the same way.
 static func file(_ name:String)->URL{name.hasPrefix("/") ? URL(fileURLWithPath:name):homeFolder.appendingPathComponent(name)}
 static func named(_ file:URL)->String?{
  let path=plain(file)
  guard holds(file) else{return nil}
  let home=plain(homeFolder)+"/"
  return path.hasPrefix(home) ? String(path.dropFirst(home.count)):path
 }
 /// Songs lie in the folder of their album, and that lies in one of these.
 static func holds(_ file:URL)->Bool{isRoot(file.standardizedFileURL.resolvingSymlinksInPath().deletingLastPathComponent().deletingLastPathComponent())}
 static func isRoot(_ url:URL)->Bool{let path=plain(url);return all.contains{plain($0)==path}}
 /// A folder with other things in it is not taken over: it gets one for Turnaround, or all that lies there would turn up in the library.
 static func place(in picked:URL)->URL{
  let url=picked.standardizedFileURL.resolvingSymlinksInPath()
  if isRoot(url) || url.lastPathComponent==name{return url}
  let inside=(try? fm.contentsOfDirectory(atPath:url.path))?.filter{$0 != ".DS_Store" && $0 != ".localized"}
  return inside?.isEmpty==true ? url:url.appendingPathComponent(name,isDirectory:true)
 }
 static func choose(_ picked:URL) throws{
  let url=place(in:picked)
  try fm.createDirectory(at:url,withIntermediateDirectories:true)
  guard fm.isWritableFile(atPath:url.path) else{throw Trouble(errorDescription:"Turnaround can’t write to this folder.")}
  if plain(url)==plain(homeFolder){reset();return}
  let d=UserDefaults.standard
  if !isRoot(url){d.set((d.stringArray(forKey:list) ?? [])+[url.path],forKey:list)}
  d.set(url.path,forKey:key);NotificationCenter.default.post(name:.newFolder,object:nil)
 }
 static func reset(){UserDefaults.standard.removeObject(forKey:key);NotificationCenter.default.post(name:.newFolder,object:nil)}
 static func show(){try? fm.createDirectory(at:folder,withIntermediateDirectories:true);NSWorkspace.shared.open(folder)}
}
