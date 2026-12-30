"""Portable Finder rules. No filenames, filesystem paths or executable actions."""
from pathlib import Path
import re

TYPES={
    'folder':('文件夹',''),
    'pdf':('PDF','pdf'),
    'image':('图像','png jpg jpeg heic heif tiff tif webp gif avif bmp raw dng jxl'),
    'text':('笔记','txt md markdown rst rtf log'),
    'document':('文档','doc docx odt pages'),
    'spreadsheet':('表格','csv tsv xls xlsx ods numbers'),
    'presentation':('演示','ppt pptx odp key'),
    'code':('代码','c cc cpp cs css go h hpp html java js jsx json kt lua m py rs rb swift toml ts tsx vue xml yaml yml'),
    'audio':('音频','wav flac aif aiff mp3 m4a aac ogg opus'),
    'video':('视频','mov mp4 m4v avi mkv webm'),
    'archive':('压缩包','tar zip 7z rar gz bz2 xz'),
    'font':('字体','ttf otf ttc woff woff2'),
    'design':('设计稿','psd ai sketch fig svg eps'),
    'book':('电子书','epub mobi azw3'),
}
EXTENSIONS={extension:key for key,(_,extensions) in TYPES.items() for extension in extensions.split()}
COLORS=['none','gray','green','purple','blue','yellow','red','orange']
KIND='scene.items/1'


def filename(k):
    return 'finder/icon-'+k+'.png'


def rules(path):
    from archive import parse,need,label,color
    need(path.is_file() and not path.is_symlink() and 0<path.stat().st_size<=16384,'items.json 需要一份不超过 16 KiB 的本地文件。')
    data=parse(path.read_bytes())
    need(isinstance(data,dict) and set(data)<={'format','style','rules'} and data.get('format')==KIND and
         data.get('style','glass') in ('glass','paper') and isinstance(data.get('rules'),dict) and data['rules'],
         '请在 items.json 填写 scene.items/1、glass 或 paper 样式和至少一条规则。')
    for key,info in data['rules'].items():
        need(key in TYPES and isinstance(info,dict) and info and set(info)<={'color','icon','tag','tagColor'},
             '文件外观不支持这条规则。可选类型有 '+'、'.join(TYPES)+'。')
        if 'color' in info:need(color(info['color']),key+' 图标颜色请用 #RRGGBB。')
        if 'icon' in info:need(info['icon'] is True and 'color' not in info,key+' 的原图标和生成色只能选一个。')
        if 'tag' in info:
            t=info['tag']
            need(label(t,24) and t.strip()==t and not re.search(r'[:/\\]',t),key+' 标签请用 1–24 个可见字符，不含路径。')
        if 'tagColor' in info:
            need('tag' in info and info['tagColor'] in COLORS,key+' 请同时填写标签和受支持的标签颜色。')
    return data


def icons(data):
    return sorted(k for k,v in data['rules'].items() if v.get('icon'))


def folder_recipe(files,used,work,source):
    """A named PNG by itself is a complete opt-in rule. No automatic tagging."""
    from archive import dump,need
    pictures={n[5:-4] for n in files if n.startswith('icon-') and n.endswith('.png')}
    if not pictures:return source
    need(all(k in TYPES for k in pictures),'不认识这个文件图标名。请用 icon-folder.png、icon-pdf.png 等，支持 '+'、'.join(TYPES)+'。')
    config=rules(source) if source else dict(format=KIND,rules={})
    need(set(icons(config))<=pictures,'items.json 声明的自定义图标不完整。')
    for kind in sorted(pictures):
        file=Path(filename(kind)).name
        need(files[file].is_file() and not files[file].is_symlink(),'请提供本机的文件图标原图，不使用链接。')
        spec=config['rules'].setdefault(kind,{})
        need('color' not in spec,file+' 和生成图标的颜色会冲突，请保留其中一种。')
        spec['icon']=True
        used.add(file)
    dest=work/'items.json'
    dest.write_bytes(dump(config))
    return dest


def add(source,components,paths,*,override=None):
    from archive import need,FILES
    names=icons(rules(source))
    components['items']={'icons':names} if names else {}
    paths[FILES['items']]=source
    for kind in names:
        rel=filename(kind)
        file=(override or source.parent)/Path(rel).name
        need(file.is_file() and not file.is_symlink(),'指定了自定义图标，请在 items.json 旁放入 '+file.name+'。')
        paths[rel]=file
