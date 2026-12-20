using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Security.AccessControl;
using System.Security.Principal;

namespace SlxdeOptimizer.App.Services;

/// <summary>
/// Orbit Tune runs as Administrator and trusts its backups, saved states and logs in
/// %ProgramData%\Orbit Tune. By default ordinary users can create files there, so a
/// non-admin program could plant a "backup" that Orbit would later write with admin rights.
/// This makes the folder admin-only (users can still read it) before anything uses it.
/// </summary>
public static class DataFolderSecurity
{
    public static string Root => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Orbit Tune");

    private static readonly SecurityIdentifier Admins = new(WellKnownSidType.BuiltinAdministratorsSid, null);
    private static readonly SecurityIdentifier System = new(WellKnownSidType.LocalSystemSid, null);

    private const FileSystemRights WriteRights = FileSystemRights.WriteData | FileSystemRights.AppendData |
        FileSystemRights.WriteExtendedAttributes | FileSystemRights.WriteAttributes | FileSystemRights.Delete |
        FileSystemRights.DeleteSubdirectoriesAndFiles | FileSystemRights.ChangePermissions | FileSystemRights.TakeOwnership;

    public static void Secure()
    {
        try
        {
            Directory.CreateDirectory(Root);
            if (IsSecure()) return;
            string icacls = Path.Combine(Environment.SystemDirectory, "icacls.exe");
            // Take ownership of everything first: an owner can always change a file's permissions.
            Run(icacls, $"\"{Root}\" /setowner *S-1-5-32-544 /T /C /Q");
            Run(icacls, $"\"{Root}\" /inheritance:r /grant:r *S-1-5-18:(OI)(CI)F *S-1-5-32-544:(OI)(CI)F *S-1-5-32-545:(OI)(CI)RX /C /Q");
            if (Directory.EnumerateFileSystemEntries(Root).Any())
                Run(icacls, $"\"{Path.Combine(Root, "*")}\" /reset /T /C /Q");
        }
        catch
        {
            // Never stop the app from opening; the next start tries again.
        }
    }

    public static bool IsSecure()
    {
        var security = new DirectoryInfo(Root).GetAccessControl();
        var owner = security.GetOwner(typeof(SecurityIdentifier)) as SecurityIdentifier;
        if (owner == null || !(owner.Equals(Admins) || owner.Equals(System))) return false;
        if (!security.AreAccessRulesProtected) return false;
        foreach (FileSystemAccessRule rule in security.GetAccessRules(true, true, typeof(SecurityIdentifier)))
        {
            if (rule.AccessControlType != AccessControlType.Allow) continue;
            var who = rule.IdentityReference as SecurityIdentifier;
            if (who != null && (who.Equals(Admins) || who.Equals(System))) continue;
            if ((rule.FileSystemRights & WriteRights) != 0) return false;
        }
        return true;
    }

    private static void Run(string file, string arguments)
    {
        using var process = Process.Start(new ProcessStartInfo(file, arguments)
        {
            CreateNoWindow = true, UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true
        });
        process?.WaitForExit(60000);
    }
}
