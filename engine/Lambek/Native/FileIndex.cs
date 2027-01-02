// The index of a folder the user let Lambek work in: the names of the files of each folder under it, with the time
// that folder last changed. Brought up to date before each use: every folder is looked at again, but only one whose
// time changed (a file added, removed or renamed in it) is read again, so the index is never older than the disk and
// a large folder is not read again in full. Sizes and dates are not kept: they are read from the disk when asked.
// Links to other folders are not followed and what is hidden is left out (as Get-ChildItem -Recurse: AppData holds the
// files of the programs, not those of the user); a folder that cannot be read is said
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

public sealed class LambekFileIndex
{
    // The full path of every file, folder by folder in the order of the walk
    public List<string> Files = new List<string>();
    // The full path of every folder, the first one left out
    public List<string> Folders = new List<string>();
    // The folders that could not be read
    public List<string> Unread = new List<string>();

    public static LambekFileIndex Refresh(string root, string indexPath)
    {
        // What the index said: for each folder, its time and the names of its files
        var known = new Dictionary<string, KeyValuePair<long, List<string>>>(StringComparer.Ordinal);
        if (File.Exists(indexPath))
        {
            string folder = null;
            List<string> names = null;
            foreach (var line in File.ReadLines(indexPath, Encoding.UTF8))
            {
                if (line.StartsWith("D\t", StringComparison.Ordinal))
                {
                    var parts = line.Split('\t');
                    if (parts.Length != 3) { folder = null; continue; }
                    folder = parts[1];
                    names = new List<string>();
                    known[folder] = new KeyValuePair<long, List<string>>(long.Parse(parts[2]), names);
                }
                else if (folder != null && line.StartsWith("F\t", StringComparison.Ordinal)) { names.Add(line.Substring(2)); }
            }
        }

        var result = new LambekFileIndex();
        var written = new StringBuilder();
        var waiting = new Stack<string>();
        waiting.Push(root);
        while (waiting.Count > 0)
        {
            var path = waiting.Pop();
            DirectoryInfo directory;
            long time;
            string[] folders;
            try
            {
                directory = new DirectoryInfo(path);
                time = directory.LastWriteTimeUtc.Ticks;
                var inside = new List<string>();
                foreach (var child in directory.EnumerateDirectories())
                {
                    // (a link to another folder is not followed: it could lead back up, or out of the folder given)
                    if (child.LinkTarget != null) continue;
                    if ((child.Attributes & FileAttributes.Hidden) != 0) continue;
                    inside.Add(child.FullName);
                }
                inside.Sort(StringComparer.Ordinal);
                folders = inside.ToArray();
            }
            catch (Exception exception) when (exception is UnauthorizedAccessException || exception is IOException || exception is System.Security.SecurityException)
            {
                result.Unread.Add(path);
                continue;
            }

            List<string> files;
            KeyValuePair<long, List<string>> before;
            if (known.TryGetValue(path, out before) && before.Key == time) { files = before.Value; }
            else
            {
                files = new List<string>();
                try { foreach (var file in directory.EnumerateFiles()) files.Add(file.Name); }
                catch (Exception exception) when (exception is UnauthorizedAccessException || exception is IOException || exception is System.Security.SecurityException)
                {
                    result.Unread.Add(path);
                    continue;
                }
                files.Sort(StringComparer.Ordinal);
            }

            if (path != root) result.Folders.Add(path);
            written.Append("D\t").Append(path).Append('\t').Append(time).Append('\n');
            foreach (var name in files)
            {
                written.Append("F\t").Append(name).Append('\n');
                result.Files.Add(Path.Combine(path, name));
            }
            // (walked in the order of the names)
            for (var i = folders.Length - 1; i >= 0; i--) waiting.Push(folders[i]);
        }

        // Written to another name first, so two runs at once never leave half an index
        var parent = Path.GetDirectoryName(indexPath);
        if (!string.IsNullOrEmpty(parent)) Directory.CreateDirectory(parent);
        var temporary = indexPath + "." + Environment.ProcessId + ".tmp";
        File.WriteAllText(temporary, written.ToString(), new UTF8Encoding(false));
        File.Move(temporary, indexPath, true);
        return result;
    }

    // The files as the disk has them now: one gone since its folder was read is never said to be there, and a hidden
    // one is left out (read here and not in the index: hiding a file does not change the time of its folder)
    public IEnumerable<FileInfo> Present()
    {
        foreach (var path in Files)
        {
            var file = new FileInfo(path);
            if (file.Exists && (file.Attributes & FileAttributes.Hidden) == 0) yield return file;
        }
    }
}
