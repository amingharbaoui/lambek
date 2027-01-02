// What a step says of the files it worked on, read in one pass: the path of each one, what tells it is still the same
// (path, size, time), and their summary in numbers. A whole user folder holds hundreds of thousands of files: read one
// by one in a script, they took minutes. Anything but files only (folders, services, processes) is left to the script
using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;

public sealed class LambekFileItems
{
    public string[] Names;
    public string[] Keys;
    public long Bytes;
    public string LargestName;
    public long LargestBytes;
    public string NewestName;
    public DateTime NewestWhen;
    public SortedDictionary<string, int> Extensions = new SortedDictionary<string, int>(StringComparer.Ordinal);

    // Null when one of them is not a file, or can no longer be read
    public static LambekFileItems Read(object[] items)
    {
        if (items == null || items.Length == 0) return null;
        PropertyInfo inside = null;
        var result = new LambekFileItems { Names = new string[items.Length], Keys = new string[items.Length] };
        for (var i = 0; i < items.Length; i++)
        {
            var file = Plain(items[i], ref inside) as FileInfo;
            if (file == null) return null;
            long length;
            DateTime when;
            long ticks;
            try
            {
                length = file.Length;
                when = file.LastWriteTime;
                ticks = file.LastWriteTimeUtc.Ticks;
            }
            catch (Exception exception) when (exception is IOException || exception is UnauthorizedAccessException) { return null; }

            var name = file.Name;
            result.Names[i] = file.FullName;
            result.Keys[i] = file.FullName + "|" + length + "|" + ticks;
            result.Bytes += length;
            // (ties go to the smaller name, so the same files always give the same sentence)
            if (i == 0 || length > result.LargestBytes || (length == result.LargestBytes && string.CompareOrdinal(name, result.LargestName) < 0))
            {
                result.LargestName = name;
                result.LargestBytes = length;
            }
            if (i == 0 || when > result.NewestWhen || (when == result.NewestWhen && string.CompareOrdinal(name, result.NewestName) < 0))
            {
                result.NewestName = name;
                result.NewestWhen = when;
            }
            var extension = Path.GetExtension(name).ToLowerInvariant();
            if (extension.Length > 0)
            {
                int count;
                result.Extensions.TryGetValue(extension, out count);
                result.Extensions[extension] = count + 1;
            }
        }
        return result;
    }

    // PowerShell hands a file over as it is, or wrapped in an object of its own that keeps it as its BaseObject. That
    // type is found by its name: this code is built without PowerShell
    private static object Plain(object item, ref PropertyInfo inside)
    {
        if (item == null || item is FileInfo) return item;
        var type = item.GetType();
        if (type.FullName != "System.Management.Automation.PSObject") return item;
        if (inside == null) inside = type.GetProperty("BaseObject");
        return inside.GetValue(item);
    }
}
