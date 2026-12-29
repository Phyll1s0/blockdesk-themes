"""Transactional local app adaptation. Plans are read-only and leased by digest.

Every target is an existing user-owned XDG config file. Changes are staged and
journaled in a private XDG_STATE_HOME directory before the first write. Undo is
strictly reverse-ordered and preflights all files; any later edit is preserved
by refusing rather than replaying a stale snapshot over it.
"""
import base64
import contextlib
import datetime as dt
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import stat
import time

import archive
import app_formats as fmt
import app_registry as registry
import palette

FORMAT = "scene.app-transaction/1"
PLAN = "scene.app-plan/1"
ID = re.compile(r"\d{8}-\d{6}-[0-9a-f]{12}\Z")
DIGEST = re.compile(r"[0-9a-f]{64}\Z")
MAX_TARGETS = 16
MAX_RECORD = 256 * 1024


def need(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def canonical(obj):
    return json.dumps(obj, sort_keys=True, ensure_ascii=False, allow_nan=False,
                      separators=(",", ":")).encode("utf-8")


def plan(adapters, doc, look, requested, targets=None, root=None):
    root = root or registry.xdg_root("config")
    targets = targets or {}
    need(look in palette.MODES, "Choose a light or dark palette.")
    need(1 <= len(requested) <= MAX_TARGETS and len(set(requested)) == len(requested),
         "Select 1–16 distinct adapters.")
    need(set(targets) <= set(requested), "Target overrides must belong to selected adapters.")
    # Shared palette semantics and contrast requirements; no user-defined value
    # types, interpolation, commands, or arbitrary script strings.
    doc = palette.validate(doc, require_readable=True)
    colors = registry.color_map(doc, look)
    public_rows = []
    operations = []
    paths = set()
    for name in requested:
        if name in registry.EXPORT_ONLY:
            public_rows.append({"id": name, "name": registry.EXPORT_ONLY[name]["name"], "status": "export-only",
                                "detail": "Use apps export; automatic activation is not implemented."})
            continue
        if name not in adapters:
            public_rows.append({"id": name, "status": "unknown", "detail": "Unmapped app. Use apps inspect and draft-adapter."})
            continue
        spec = adapters[name]
        base = {"id": name, "name": spec["name"], "parser": spec["parser"], "documentation": spec["documentation"]}
        try:
            relative = registry.select_target(spec, root, targets.get(name))
            need(relative not in paths, "Another selected adapter targets the same file.")
            paths.add(relative)
            before, meta = registry.read_config(root, relative)
            need(meta["mode"] <= 0o777, "Config has special permission bits; no changes made.")
            result, changes = registry.edit(spec, before, colors)
            row = dict(base, target=relative, status="same" if before == result else "ready",
                       before_sha256=meta["sha256"], after_sha256=digest(result),
                       before_size=len(before), after_size=len(result), changes=changes,
                       adapter_sha256=digest(canonical(spec)),
                       detail="Only these color fields are managed; reload/restart the app manually.")
            public_rows.append(row)
            if before != result:
                operations.append({"adapter": name, "parser": spec["parser"], "target": relative,
                                   "before": before, "after": result, "meta": meta, "changes": changes,
                                   "spec_sha256": row["adapter_sha256"], "spec": spec})
        except (ValueError, OSError, UnicodeError) as exc:
            # Do not echo malformed JSON, TOML, or application content.
            detail = str(exc)[:240] if isinstance(exc, ValueError) else "Configuration path could not be accessed safely."
            public_rows.append(dict(base,status="blocked",detail=detail))
    valid = all(row["status"] in ("ready", "same") for row in public_rows)
    report = {"format": PLAN, "config_root": str(root), "mode": look, "palette_sha256": digest(canonical(doc)),
              "rows": public_rows, "ready": valid, "changed_files": len(operations),
              "message": "Read-only color plan. Review every target; require this exact digest to apply."}
    # The digest binds actual before/after bytes AND descriptor identity,
    # explicit choices, current XDG root, file mode/inode. Re-plan at apply.
    binding = dict(report)
    binding["lease"] = [{"target": x["target"], "meta": x["meta"]} for x in operations]
    report["digest"] = digest(canonical(binding))
    return report, operations


def private_directory(path):
    """Create a user-private directory hierarchy through pinned dirfds.
    System /home or sticky /tmp may be ancestors, but the XDG state root and all
    transaction subdirectories must not be symlinks or writable by other UIDs.
    """
    path = Path(path)
    state_root = registry.xdg_root("state")
    need(path == state_root or state_root in path.parents, "Private journal outside XDG_STATE_HOME.")
    need(path.is_absolute() and ".." not in path.parts, "Unsafe transaction path.")
    fd = os.open("/", os.O_RDONLY|os.O_DIRECTORY|os.O_CLOEXEC)
    current = Path("/")
    try:
        for piece in path.parts[1:]:
            current /= piece
            try:
                child = os.open(piece, os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC, dir_fd=fd)
            except FileNotFoundError:
                # The caller explicitly selected the normal XDG state location.
                # Never create ancestors of an arbitrary configured parent
                # outside the current user's home or a private temporary tree.
                parent_info = os.fstat(fd)
                need(parent_info.st_uid == os.getuid(), "Cannot create a state directory in a system-owned parent.")
                os.mkdir(piece, 0o700, dir_fd=fd)
                os.fsync(fd)
                child = os.open(piece, os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC, dir_fd=fd)
            os.close(fd)
            fd = child
            if current == state_root or state_root in current.parents:
                info = os.fstat(fd)
                need(stat.S_ISDIR(info.st_mode) and info.st_uid == os.getuid() and not info.st_mode & 0o022,
                     "State directory is not safely owned.")
        info = os.fstat(fd)
        need(not info.st_mode & 0o077, "Transaction directory must be private (0700).")
        return fd
    except BaseException:
        os.close(fd)
        raise


def state_path():
    return registry.xdg_root("state")/"scenepack"/"apps-v1"


def _open_state(create):
    root = state_path()
    if create:
        return private_directory(root)
    try:
        fd = registry.open_directory(root, owner_from=registry.xdg_root("state"))
    except FileNotFoundError:
        return None
    try:
        need(not os.fstat(fd).st_mode & 0o077, "Transaction directory must be private (0700).")
        return fd
    except BaseException:
        os.close(fd)
        raise


def _owned_regular(info, private=False):
    mode_mask = 0o077 if private else 0o022
    return (stat.S_ISREG(info.st_mode) and info.st_uid == os.getuid() and info.st_nlink == 1
            and not info.st_mode & mode_mask and stat.S_IMODE(info.st_mode) <= 0o777)


def read_at(fd, name, maximum, private=False, want_info=False):
    child = os.open(name, os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK|os.O_CLOEXEC, dir_fd=fd)
    try:
        info = os.fstat(child)
        need(_owned_regular(info, private) and 0 <= info.st_size <= maximum, "Unsafe or oversized file.")
        buf = bytearray()
        while len(buf) <= maximum:
            chunk = os.read(child, min(65536,maximum+1-len(buf)))
            if not chunk:
                break
            buf.extend(chunk)
        after = os.fstat(child)
        need(len(buf) <= maximum and (info.st_dev,info.st_ino,info.st_size,info.st_mtime_ns,info.st_ctime_ns) ==
             (after.st_dev,after.st_ino,after.st_size,after.st_mtime_ns,after.st_ctime_ns), "File changed while being read.")
        if want_info:
            return bytes(buf), info
        return bytes(buf)
    finally:
        os.close(child)


def write_new(fd, name, data, mode=0o600):
    child = os.open(name, os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC, mode, dir_fd=fd)
    try:
        view = memoryview(data)
        while view:
            written = os.write(child, view)
            need(written > 0, "Cannot write new file.")
            view = view[written:]
        os.fchmod(child,mode)
        os.fsync(child)
    except BaseException:
        os.close(child)
        try:
            os.unlink(name,dir_fd=fd)
        except OSError:
            pass
        raise
    os.close(child)
    os.fsync(fd)


def save_record(fd, record):
    data = canonical(record)+b"\n"
    need(len(data) <= MAX_RECORD, "Transaction receipt too large.")
    tmp = ".receipt-"+secrets.token_hex(10)
    write_new(fd,tmp,data)
    try:
        try:
            info = os.stat("receipt.json",dir_fd=fd,follow_symlinks=False)
            need(_owned_regular(info,True), "Transaction receipt is not a private regular file.")
        except FileNotFoundError:
            pass
        os.replace(tmp,"receipt.json",src_dir_fd=fd,dst_dir_fd=fd)
        os.fsync(fd)
    finally:
        try:
            os.unlink(tmp,dir_fd=fd)
        except FileNotFoundError:
            pass


@contextlib.contextmanager
def lock(create=True):
    need(os.geteuid() != 0, "Run as the normal desktop user, never root.")
    fd = _open_state(create)
    need(fd is not None, "No app transaction journal exists.")
    child = None
    try:
        child=os.open(".lock",os.O_RDWR|os.O_CREAT|os.O_NOFOLLOW|os.O_NONBLOCK|os.O_CLOEXEC,0o600,dir_fd=fd)
        info=os.fstat(child)
        need(_owned_regular(info,True) and not info.st_size,"Unsafe transaction lock.")
        try:
            fcntl.flock(child,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise ValueError("Another app theme transaction is running.") from exc
        need(os.path.samestat(os.fstat(child),os.stat(".lock",dir_fd=fd,follow_symlinks=False)), "Transaction lock changed.")
        yield fd
    finally:
        if child is not None:
            os.close(child)
        os.close(fd)


def open_transaction(fd, token):
    need(isinstance(token,str) and ID.fullmatch(token),"Invalid transaction ID.")
    child=os.open(token,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC,dir_fd=fd)
    try:
        i=os.fstat(child)
        need(stat.S_ISDIR(i.st_mode) and i.st_uid == os.getuid() and not i.st_mode & 0o077,"Unsafe transaction directory.")
        return child
    except BaseException:
        os.close(child)
        raise


def load_record(fd, token):
    try:
        record = json.loads(read_at(fd,"receipt.json",MAX_RECORD,True))
    except (OSError, json.JSONDecodeError) as exc:
        raise ValueError("App transaction record is missing or unreadable.") from exc
    need(isinstance(record,dict) and record.get("format")==FORMAT and record.get("id")==token and
         record.get("config_root")==str(registry.xdg_root("config")) and
         record.get("state") in ("prepared","applying","installed","partial","restoring","restored","rolled-back") and
         isinstance(record.get("created_ns"),int) and record["created_ns"]>0 and
         isinstance(record.get("steps"),list) and 1<=len(record["steps"])<=MAX_TARGETS, "Invalid or unrelated transaction record.")
    seen=set()
    for i,step in enumerate(record["steps"]):
        need(isinstance(step,dict) and step.get("index")==i and step.get("target") not in seen and
             step.get("status") in ("pending","written","restored") and
             isinstance(step.get("mode"),int) and 0<=step["mode"]<=0o777 and not step["mode"]&0o022 and
             all(isinstance(step.get(k),str) and DIGEST.fullmatch(step[k]) for k in ("before_sha256","after_sha256","spec_sha256")),
             "Invalid transaction step.")
        target=step["target"]
        adapter=step.get("adapter")
        need(isinstance(adapter,str) and registry.ID.fullmatch(adapter), "Invalid stored adapter.")
        if adapter.startswith("local-"):
            registry.validate_relative(target,step.get("parser"),local=True)
        else:
            need(adapter in registry.BUILTINS and target in registry.BUILTINS[adapter]["targets"],
                 "Stored target no longer belongs to a built-in adapter.")
        for field in ("restore_from_sha256", "restored_sha256"):
            if field in step:
                need(isinstance(step[field],str) and DIGEST.fullmatch(step[field]), "Invalid selective restore digest.")
        need(("restore_from_sha256" in step)==("restored_sha256" in step), "Incomplete selective restore record.")
        seen.add(target)
    return record


def histories(fd):
    records=[]
    for token in os.listdir(fd):
        if not ID.fullmatch(token):
            continue
        child=open_transaction(fd,token)
        try:
            if "receipt.json" not in os.listdir(child):
                # No receipt means the durable prepared stage had not finished,
                # so no configuration was modified.
                records.append({"id":token,"state":"unprepared","created_ns":0,"steps":[]})
                continue
            record=load_record(child,token)
            records.append(record)
        finally:
            os.close(child)
    return sorted(records,key=lambda r:r["created_ns"],reverse=True)


def history():
    fd=_open_state(False)
    if fd is None:
        return {"transactions":[]}
    try:
        values=histories(fd)
        return {"transactions":[{"id":r["id"],"state":r["state"],"created_ns":r["created_ns"],
                                  "targets":[{"adapter":s["adapter"],"target":s["target"],"status":s["status"]}
                                             for s in r["steps"]]} for r in values]}
    finally:
        os.close(fd)


def check_new_transaction(fd):
    unsettled=[x["id"] for x in histories(fd) if x["state"] in ("prepared","applying","partial","restoring")]
    need(not unsettled, "Recover incomplete transaction first: "+", ".join(unsettled[:3]))


def replace_config(root, relative, expected_hash, new, mode, *, expected_meta=None):
    """Replace via same-directory temp and a freshly validated lease.
    File identity/content and mode are checked twice; no symlinks/hardlinks.
    This is not a cross-process CAS against hostile same-UID programs between
    the final check and rename; users should close auto-saving config editors.
    """
    fd,name=registry.open_parent(root,relative)
    tmp=".scenepack-"+secrets.token_hex(12)+".tmp"
    try:
        current,info=read_at(fd,name,fmt.MAX_FILE,want_info=True)
        need(digest(current)==expected_hash and stat.S_IMODE(info.st_mode)==mode,
             "Configuration data or permissions changed after preview; preserved current file.")
        if expected_meta is not None:
            need((info.st_dev,info.st_ino)==(expected_meta["device"],expected_meta["inode"]),
                 "Configuration identity changed after preview.")
        write_new(fd,tmp,new,0o600)
        tempfd=os.open(tmp,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC,dir_fd=fd)
        try:
            os.fchmod(tempfd,mode)
            os.fsync(tempfd)
        finally:
            os.close(tempfd)
        check,other=read_at(fd,name,fmt.MAX_FILE,want_info=True)
        need(digest(check)==expected_hash and (info.st_ino,info.st_dev,info.st_ctime_ns,info.st_mtime_ns)==
             (other.st_ino,other.st_dev,other.st_ctime_ns,other.st_mtime_ns) and stat.S_IMODE(other.st_mode)==mode,
             "Configuration changed during staging; preserved current file.")
        os.replace(tmp,name,src_dir_fd=fd,dst_dir_fd=fd)
        os.fsync(fd)
        actual,verified=read_at(fd,name,fmt.MAX_FILE,want_info=True)
        need(digest(actual)==digest(new) and stat.S_IMODE(verified.st_mode)==mode,
             "Configuration read-back failed; retain recovery journal.")
    finally:
        try:
            os.unlink(tmp,dir_fd=fd)
        except FileNotFoundError:
            pass
        os.close(fd)


def _blob(fd, step, kind):
    data=read_at(fd,f"{step['index']:02d}-{kind}.bin",fmt.MAX_FILE,True)
    need(digest(data)==step[kind+"_sha256"], "Transaction backup integrity check failed.")
    return data


def states(record, journal_fd):
    root=registry.xdg_root("config")
    rows=[]
    for s in record["steps"]:
        # Validate both backups even on verification and before restoration.
        _blob(journal_fd,s,"before"); _blob(journal_fd,s,"after")
        try:
            current,meta=registry.read_config(root,s["target"])
            h=meta["sha256"]
            mode=meta["mode"]
            if mode!=s["mode"]:
                value="conflict"
            elif h==s["before_sha256"]:
                value="original"
            elif h==s.get("restored_sha256"):
                value="restored-with-edits"
            elif h==s.get("restore_from_sha256"):
                value="selective-pending"
            elif h==s["after_sha256"]:
                value="applied"
            else:
                value="conflict"
        except (ValueError,OSError):
            value="missing-or-unsafe"
        rows.append({"target":s["target"],"adapter":s["adapter"],"status":value})
    return rows


def verify(token):
    fd=_open_state(False)
    need(fd is not None,"No transaction journal.")
    child=open_transaction(fd,token)
    try:
        record=load_record(child,token)
        rows=states(record,child)
        return {"id":token,"state":record["state"],"rows":rows,
                "message":"Content and mode read-back only, not a visual/runtime claim."}
    finally:
        os.close(child)
        os.close(fd)


def stored_spec(fd,step):
    data=read_at(fd,f"{step['index']:02d}-spec.json",65536,True)
    need(digest(data)==step["spec_sha256"], "Stored adapter integrity check failed.")
    spec=json.loads(data)
    registry._metadata(spec,step["adapter"].startswith("local-"))
    need(spec["id"]==step["adapter"] and spec["parser"]==step["parser"] and step["target"] in spec["targets"],
         "Stored adapter target does not match the transaction.")
    return spec


def selective_candidates(record,journal_fd,rows,preserve):
    root=registry.xdg_root("config")
    choices={}
    conflicts=[]
    for i,(step,row) in enumerate(zip(record["steps"],rows)):
        status=row["status"]
        if status=="selective-pending":
            # A previously authorized selective undo was interrupted. Resume
            # its exact durable candidate, never recompute against unknown edits.
            data=read_at(journal_fd,f"{step['index']:02d}-restore.bin",fmt.MAX_FILE,True)
            need(digest(data)==step["restored_sha256"],"Selective restore candidate integrity check failed.")
            choices[i]={"data":data,"from":step["restore_from_sha256"],"existing":True}
            continue
        if status in ("original","applied","restored-with-edits"):
            continue
        if status!="conflict" or not preserve or "restored_sha256" in step:
            conflicts.append(row["target"])
            continue
        try:
            current,meta=registry.read_config(root,step["target"])
            need(meta["mode"]==step["mode"],"File permission changed.")
            spec=stored_spec(journal_fd,step)
            original=_blob(journal_fd,step,"before")
            after=_blob(journal_fd,step,"after")
            if spec["policy"]=="managed-block":
                candidate,changed=fmt.restore_managed(current,original,after,spec["id"])
            else:
                candidate,changed=fmt.restore_structured(current,original,after,spec["parser"],spec["bindings"])
            choices[i]={"data":candidate,"from":meta["sha256"],"existing":False,"fields":changed}
        except (OSError, ValueError, UnicodeError, KeyError) as exc:
            conflicts.append(row["target"]+" (managed color or format conflict)")
    return choices,conflicts


def reverse(record,journal_fd,final_state,preserve=False,rollback=False):
    current=states(record,journal_fd)
    choices,conflicts=selective_candidates(record,journal_fd,current,preserve)
    if conflicts and not rollback:
        raise ValueError("Current file has later managed edits, unsafe permissions or unsupported syntax; no restoration performed: "+", ".join(conflicts))
    root=registry.xdg_root("config")
    # Stage every selective candidate before touching any config. A journal
    # crash can only leave recoverable hashes and private files.
    for i,option in choices.items():
        step=record["steps"][i]
        if not option["existing"]:
            filename=f"{step['index']:02d}-restore.bin"
            # A crash before saving the record could leave an unreferenced
            # candidate; don't overwrite it, but a matching candidate is safe.
            try:
                write_new(journal_fd,filename,option["data"])
            except FileExistsError:
                need(read_at(journal_fd,filename,fmt.MAX_FILE,True)==option["data"],"Previous restore candidate differs; retain journal for review.")
            step["restore_from_sha256"]=option["from"]
            step["restored_sha256"]=digest(option["data"])
    record["state"]="restoring"
    save_record(journal_fd,record)
    try:
        for i in reversed(range(len(record["steps"]))):
            step=record["steps"][i]
            if i in choices:
                option=choices[i]
                if digest(option["data"])!=option["from"]:
                    replace_config(root,step["target"],option["from"],option["data"],step["mode"])
            elif current[i]["status"]=="applied":
                original=_blob(journal_fd,step,"before")
                replace_config(root,step["target"],step["after_sha256"],original,step["mode"])
            elif current[i]["status"] not in ("original","restored-with-edits"):
                # Automatic error rollback still restores non-conflicting
                # preceding writes while preserving concurrent user edits.
                continue
            step["status"]="restored"
            save_record(journal_fd,record)
        final=states(record,journal_fd)
        need(not conflicts and all(r["status"] in ("original","restored-with-edits") for r in final),
             "Some original values could not be restored; later edits were preserved.")
        record["state"]=final_state
        save_record(journal_fd,record)
        return final
    except BaseException:
        record["state"]="partial"
        save_record(journal_fd,record)
        raise

def apply(adapters,doc,mode,requested,expect,targets=None):
    need(isinstance(expect,str) and DIGEST.fullmatch(expect),"Use the exact digest returned by apps plan (--expect).")
    need(os.geteuid()!=0,"Run as your normal desktop user.")
    # An invalid preview does not even create the journal.
    initial,_=plan(adapters,doc,mode,requested,targets)
    need(initial["ready"] and initial["digest"]==expect,"Plan blocked or stale; preview again before applying.")
    if not initial["changed_files"]:
        return {"changed":[],"message":"Selected files already match; no configuration or history writes."}
    with lock() as fd:
        check_new_transaction(fd)
        report,ops=plan(adapters,doc,mode,requested,targets)
        need(report["ready"] and report["digest"]==expect,"Plan changed during staging; no configuration modified.")
        token=dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d-%H%M%S-")+secrets.token_hex(6)
        os.mkdir(token,0o700,dir_fd=fd)
        os.fsync(fd)
        child=open_transaction(fd,token)
        try:
            record={"format":FORMAT,"id":token,"state":"prepared","created_ns":time.time_ns(),
                    "config_root":report["config_root"],"plan_digest":expect,"steps":[]}
            for i,op in enumerate(ops):
                write_new(child,f"{i:02d}-before.bin",op["before"])
                write_new(child,f"{i:02d}-after.bin",op["after"])
                write_new(child,f"{i:02d}-spec.json",canonical(op["spec"]))
                record["steps"].append({"index":i,"adapter":op["adapter"],"parser":op["parser"],"target":op["target"],
                                        "spec_sha256":op["spec_sha256"],"before_sha256":op["meta"]["sha256"],
                                        "after_sha256":digest(op["after"]),"mode":op["meta"]["mode"],"status":"pending"})
            save_record(child,record)
            record["state"]="applying"
            save_record(child,record)
            try:
                for step,op in zip(record["steps"],ops):
                    replace_config(registry.xdg_root("config"),step["target"],step["before_sha256"],
                                   op["after"],step["mode"],expected_meta=op["meta"])
                    step["status"]="written"
                    save_record(child,record)
                verified=states(record,child)
                need(all(row["status"]=="applied" for row in verified),"Some applied settings could not be verified.")
                record["state"]="installed"
                save_record(child,record)
            except BaseException as exc:
                try:
                    reverse(record,child,"rolled-back",rollback=True)
                except Exception as failure:
                    record["state"]="partial"
                    save_record(child,record)
                    raise ValueError(f"Application interrupted; current edits preserved. Recovery transaction {token}: {failure}") from exc
                raise ValueError(f"Application stopped; previous bytes restored. Transaction {token}.") from exc
            return {"id":token,"state":"installed","changed":[s["target"] for s in record["steps"]],
                    "rows":verified,"message":"Color config files written and verified. Reload or restart apps yourself; no app was launched."}
        finally:
            os.close(child)


def undo(token,dry_run=False,preserve=False):
    if dry_run:
        fd=_open_state(False)
        need(fd is not None,"No transaction journal.")
        child=open_transaction(fd,token)
        try:
            record=load_record(child,token)
            rows=states(record,child)
            choices,conflicts=selective_candidates(record,child,rows,preserve)
            data={"id":token,"state":record["state"],"rows":rows,"ready":not conflicts,
                  "selective":[rows[i]["target"] for i in choices],"conflicts":conflicts,
                  "message":"Preview only. Actual undo must be the latest outstanding transaction."}
            return data
        finally:
            os.close(child)
            os.close(fd)
    with lock(create=False) as fd:
        active=[r for r in histories(fd) if r["state"] not in ("restored","rolled-back","unprepared")]
        need(active and active[0]["id"]==token,"Undo the latest outstanding app transaction first.")
        child=open_transaction(fd,token)
        try:
            record=load_record(child,token)
            final=reverse(record,child,"restored",preserve)
            return {"id":token,"state":"restored","rows":final,
                    "message":"Original configuration restored. Selective restoration preserves unrelated manual edits. No apps reloaded."}
        finally:
            os.close(child)
