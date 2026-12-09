import nedplugin
import std/[algorithm, strutils, strformat]
import std/envvars
import yottadb
import ydbutils


requiresNed(">= 6.31")
pluginInfo(version = "1.0.0", author = "Lothar Joeckel", homepage = "https://github.com/foxoman/ned", license = "GPL-3.0-or-later")
permission("shell", "Access to YottaDB")

language("m", LangSpec(name: "M", lineComment: "", keywords: @[]))

const specialVars = [
    "$ESTACK", "$ETRAP", "$HOROLOG", "$IO", "$JOB", "$PRINCIPAL", "$QUIT", "$STACK", "$STORAGE", "$SYSTEM", "$REFERENCE",
    "$TLEVEL", "$TRESTART", "$X", "$Y", "$ZA", "$ZALLOCSTOR", "$ZAUDIT", "$ZCHSET", "$ZCLOSE", "$ZCSTATUS", "$ZDATEFORM",
    "$ZDIRECTORY", "$ZEDITOR", "$ZEOF", "$ZERROR", "$ZGBLDIR", "$ZHOROLOG", "$ZININTERRUPT", "$ZINTERRUPT", "$ZIO",
    "$ZJOB", "$ZLEVEL", "$ZMALLOCLIM", "$ZMAXTPTIME", "$ZMODE", "$ZONLNRLBK", "$ZPATNUMERIC", "$ZPIN", "$ZPOSITION", "$ZPOUT",
    "$ZPROMPT", "$ZQUIT", "$ZREALSTOR", "$ZRELDATE", "$ZROUTINES", "$ZSTATUS", "$ZSTEP", "$ZSTRPLLIM", "$ZSYSTEM", "$ZTIMEOUT",
    "$ZUSEDSTOR", "$ZUT", "$ZVERSION", "$ZYRELEASE"]
const specialXvars = [
     "$DEVICE", "$ECODE", "$KEY", "$ZCMDLINE", "$ZKEY", "$ZCOMPILE", "$ZB", "$ZTEXIT",
    "$ZYSQLNULL", "$ZSOURCE", "$ZYERROR", "$ZYINTRSIG", "$ZTRAP"]
  
#settingDef("count", true, "ydb: Count globals")
#settingDef("rows", 1000, "Number of rows")
const countRows = true
const maxRows = 5000

type KeyVal* = object
  name*: string
  value*: string

proc keyValToLists(kv: seq[KeyVal]): (seq[string], seq[string]) =
  var s1, s2: seq[string]
  for i in 0 ..< kv.len:
    s1.add(kv[i].name)
    s2.add(kv[i].value)
  return (s1, s2)
  

proc loadGlobals(): seq[KeyVal] =
  var keyCount = 0
  for global in getGlobals():
    for count in OrderItr @global.count:
      result.add(KeyVal(name: global, value: $count))
      inc(keyCount, count)
  result.sort(proc (x, y: KeyVal): int = cmp(x.name, y.name))
  message($result.len & " Globals / " & $keycount & " keys")

  
proc listRows(global: string) =
  var keys, values: seq[string]
  var cnt = maxRows
  for (key, value) in QueryItr @global.kv:
    keys.add(key)
    values.add(value)
    dec cnt
    if cnt == 0: break
  let i = pick(global, keys, values)
  if i>=0:
    let t = newTab(keys[i], values[i], "m")


proc listSpecialVars() =
  var vars: seq[KeyVal]
  for varname in specialVars:
    var kv: KeyVal
    kv.name = varname
    try: kv.value = Get @varname
    except: kv.value = "-"
    vars.add(kv)

  for varname in specialXvars:
    var kv: KeyVal
    kv.name = varname
    try: kv.value =  Get @varname
    except: kv.value = "-"
    vars.add(kv)
  message("have " & $vars.len & " variables")
  vars.sort(proc (x, y: KeyVal): int = cmp(x.name, y.name))
  let (keys, values) = keyValToLists(vars)
  discard pick("YottaDB Special Vars", keys, values)


proc listEnvironment() =
  var vars: seq[KeyVal]
  for (key, value) in envPairs():
    if key.startsWith("ydb") or key.startsWith("gtm"):
      vars.add(KeyVal(name: key, value: value))
  vars.sort(proc (x, y: KeyVal): int = cmp(x.name, y.name))
  let (keys, values) = keyValToLists(vars)
  discard pick("YottaDB Environment Vars", keys, values)
      
  

command "ydb: Globals…":
  let globals = loadGlobals()
  let (keys, vals) = keyValToLists(globals)
  let i = pick("YottaDB globals", keys, vals)
  if i >= 0:
    listRows(keys[i])
  
command "ydb: Special Vars…":
  listSpecialVars()

command "ydb: List environment…":
  listEnvironment()
  
command "ydb: List Global…":
  var global = ask("Global Name: ")
  if not global.startsWith("^"): global = "^" & global
  listRows(global)

command "ydb: Statistics…":
  proc append(buf: Buf, line: string) =
    var cur = buf.cursor()
    if not line.endsWith("\n"): buf.insert(cur, line & "\n")
    else: buf.insert(cur, line)
    inc cur.line
    buf.setCursor(cur)
    
  let buf = newTab("Global's statistics", "", "tsv")
  let T = '\t'

  append(buf, &"Global{T}Order{T}Query{T}Key{T}Data{T}MinKey{T}MinVal{T}MaxKey{T}MaxVal{T}Duration")
  
  for global in getGlobals():
    let s = countGlobalDetail(global)
    append(buf, &"{s.global}{T}{s.ordercnt}{T}{s.querycnt}{T}{s.keylen}{T}{s.valuelen}{T}{s.minkey}{T}{s.minvalue}{T}{s.maxkey}{T}{s.maxvalue}{T}{s.duration}")
  buf.markSaved()

  
onSaveTab("m") do (ev: Event):
  if not ev.buf.dirty: return
  
  let data = ev.buf.text
  let gbl = ev.buf.title
  Set: @gbl = data
  ev.buf.markSaved()
  status(gbl & " saved")

