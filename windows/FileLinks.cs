using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using Map=System.Collections.Generic.Dictionary<string,object>;

namespace ScenePack {
// An opt-in, portable set of Explorer shortcuts. Original items are never written.
internal sealed partial class Cabinet {
    static readonly HashSet<string> documentTypes=new HashSet<string>((
        "pdf png jpg jpeg heic heif tiff tif webp gif avif bmp raw dng jxl ico txt md markdown rst rtf log "+
        "doc docx odt pages csv tsv xls xlsx ods numbers ppt pptx odp key c cc cpp cs css go h hpp java json kt "+
        "lua m rs rb swift toml ts tsx vue xml yaml yml ipynb wav flac aif aiff mp3 m4a aac ogg opus mov mp4 m4v "+
        "avi mkv webm tar zip 7z rar gz bz2 xz scenepack blockskin ttf otf ttc woff woff2 psd ai sketch fig svg eps "+
        "epub mobi azw3").Split(' '),StringComparer.OrdinalIgnoreCase);
    static bool Linkable(string path){
        try{
            if((File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0)return false;
            return Directory.Exists(path)||documentTypes.Contains(Path.GetExtension(path).TrimStart('.'));
        }catch(IOException){return false;}catch(UnauthorizedAccessException){return false;}
    }
    static void WriteArt(string output,string kind,Map art){
        const int size=256;
        using(var bitmap=new Bitmap(size,size,PixelFormat.Format32bppArgb))
        using(var g=Graphics.FromImage(bitmap)){
            g.SmoothingMode=SmoothingMode.AntiAlias;g.InterpolationMode=InterpolationMode.HighQualityBicubic;
            if(!String.IsNullOrEmpty(art.Get("image"))){
                using(var icon=Image.FromFile(art.Get("image")))g.DrawImage(icon,0,0,size,size);
            }else{
                string hex=art.Get("color");
                var c=System.Text.RegularExpressions.Regex.IsMatch(hex,"^#[a-fA-F0-9]{6}$")?ColorTranslator.FromHtml(hex):Color.SteelBlue;
                using(var brush=new LinearGradientBrush(new Point(0,0),new Point(180,260),ControlLight(c),c)){
                    using(var card=new GraphicsPath()){
                        card.AddArc(24,9,48,48,180,90);card.AddLine(48,9,170,9);
                        card.AddLine(170,9,232,71);card.AddArc(184,199,48,48,0,90);
                        card.AddArc(24,199,48,48,90,90);card.CloseFigure();g.FillPath(brush,card);
                    }
                }
                using(var fold=new SolidBrush(Color.FromArgb(133,255,255,255)))
                    g.FillPolygon(fold,new[]{new Point(170,10),new Point(170,72),new Point(231,72)});
                string text=kind.Substring(0,Math.Min(4,kind.Length)).ToUpperInvariant();
                using(var font=new Font("Segoe UI",51,FontStyle.Bold,GraphicsUnit.Pixel))
                using(var fmt=new StringFormat{Alignment=StringAlignment.Center,LineAlignment=StringAlignment.Center})
                    g.DrawString(text,font,c.GetBrightness()>.59f?Brushes.MidnightBlue:Brushes.White,new Rectangle(20,88,216,120),fmt);
            }
            using(var data=new MemoryStream()){
                bitmap.Save(data,ImageFormat.Png);
                using(var f=new BinaryWriter(new FileStream(output,FileMode.CreateNew,FileAccess.Write),Files.Utf8)){
                    f.Write((ushort)0);f.Write((ushort)1);f.Write((ushort)1);
                    f.Write(0);f.Write((ushort)1);f.Write((ushort)32);
                    f.Write((int)data.Length);f.Write(22);f.Write(data.ToArray());
                }
            }
        }
    }
    static Color ControlLight(Color c){
        return Color.FromArgb((c.R*3+255)/4,(c.G*3+255)/4,(c.B*3+255)/4);
    }
    internal string ExportLinks(Map[] rows,Map art,string folder){
        var files=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
        lock(gate){
            foreach(var row in rows){
                string file=Resolve(row.Get("id")),type=row.Get("type");
                if(!Linkable(file)||!art.ContainsKey(type)||!System.Text.RegularExpressions.Regex.IsMatch(type,"^[a-z]+$")||
                    !String.Equals(Path.GetDirectoryName(file),dir,StringComparison.OrdinalIgnoreCase))
                    throw new IOException("已选项目发生变化，请刷新文件柜。");
                files.Add(file,type);
            }
        }
        string output=Path.Combine(folder,"景匣快捷方式 "+DateTime.Now.ToString("yyyyMMdd-HHmmss")+"-"+Guid.NewGuid().ToString("N").Substring(0,4));
        string icons=Path.Combine(output,"图标");
        if(Directory.Exists(output))throw new IOException("已有同名目录，已保留。");
        Directory.CreateDirectory(icons);
        foreach(string type in files.Values.Distinct())
            WriteArt(Path.Combine(icons,type+".ico"),type,(Map)art[type]);
        foreach(var file in files){
            string icon=Path.Combine(icons,file.Value+".ico");
            string label=((Map)art[file.Value]).Get("label");
            if(!Linkable(file.Key))throw new IOException("原文件已移动，请重新选择。");
            Files.Link(file.Key,Path.Combine(output,Path.GetFileName(file.Key)+".lnk"),"",
                       (label.Length>0?label+" · ":"")+"景匣快捷方式",icon);
        }
        return output;
    }
}
}
