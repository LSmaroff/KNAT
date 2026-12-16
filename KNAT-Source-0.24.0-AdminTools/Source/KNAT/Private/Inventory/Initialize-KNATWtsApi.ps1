function Initialize-KNATWtsApi {
    [CmdletBinding()]
    param ()

    if ('KNAT.Native.WtsApi' -as [type]) {
        return
    }

    $source = @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Net;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

namespace KNAT.Native
{
    public enum WTS_CONNECTSTATE_CLASS
    {
        Active, Connected, ConnectQuery, Shadow, Disconnected,
        Idle, Listen, Reset, Down, Init
    }

    public enum WTS_INFO_CLASS
    {
        InitialProgram = 0, ApplicationName = 1, WorkingDirectory = 2,
        OEMId = 3, SessionId = 4, UserName = 5, WinStationName = 6,
        DomainName = 7, ConnectState = 8, ClientBuildNumber = 9,
        ClientName = 10, ClientDirectory = 11, ClientProductId = 12,
        ClientHardwareId = 13, ClientAddress = 14, ClientDisplay = 15,
        ClientProtocolType = 16, SessionInfo = 24
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct WTS_SESSION_INFO
    {
        public Int32 SessionID;
        public IntPtr pWinStationName;
        public WTS_CONNECTSTATE_CLASS State;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct WTS_CLIENT_ADDRESS
    {
        public Int32 AddressFamily;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 20)]
        public byte[] Address;
    }

    // WTSINFOW. The times are FILETIME values in UTC; zero means the time is not known.
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct WTS_INFO
    {
        public WTS_CONNECTSTATE_CLASS State;
        public Int32 SessionId;
        public Int32 IncomingBytes;
        public Int32 OutgoingBytes;
        public Int32 IncomingFrames;
        public Int32 OutgoingFrames;
        public Int32 IncomingCompressedBytes;
        public Int32 OutgoingCompressedBytes;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string WinStationName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 17)]
        public string Domain;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 21)]
        public string UserName;
        public Int64 ConnectTime;
        public Int64 DisconnectTime;
        public Int64 LastInputTime;
        public Int64 LogonTime;
        public Int64 CurrentTime;
    }

    public sealed class WtsSessionRecord
    {
        public Int32 SessionId { get; set; }
        public string SessionName { get; set; }
        public string State { get; set; }
        public string UserName { get; set; }
        public string DomainName { get; set; }
        public string ClientName { get; set; }
        public string ClientAddress { get; set; }
        public UInt16 ProtocolType { get; set; }
        public DateTime? LogonTime { get; set; }
        public TimeSpan? IdleTime { get; set; }
    }

    public static class WtsApi
    {
        [DllImport("Wtsapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern IntPtr WTSOpenServer(string serverName);

        [DllImport("Wtsapi32.dll")]
        private static extern void WTSCloseServer(IntPtr serverHandle);

        [DllImport("Wtsapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool WTSEnumerateSessions(
            IntPtr serverHandle, Int32 reserved, Int32 version,
            out IntPtr sessionInfo, out Int32 count);

        [DllImport("Wtsapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool WTSQuerySessionInformation(
            IntPtr serverHandle, Int32 sessionId, WTS_INFO_CLASS infoClass,
            out IntPtr buffer, out Int32 bytesReturned);

        [DllImport("Wtsapi32.dll")]
        private static extern void WTSFreeMemory(IntPtr memory);

        private static string QueryString(IntPtr server, Int32 sessionId, WTS_INFO_CLASS infoClass)
        {
            IntPtr buffer = IntPtr.Zero;
            Int32 bytes = 0;
            try
            {
                if (!WTSQuerySessionInformation(server, sessionId, infoClass, out buffer, out bytes) || buffer == IntPtr.Zero)
                    return null;
                return Marshal.PtrToStringUni(buffer);
            }
            finally
            {
                if (buffer != IntPtr.Zero) WTSFreeMemory(buffer);
            }
        }

        private static UInt16 QueryUInt16(IntPtr server, Int32 sessionId, WTS_INFO_CLASS infoClass)
        {
            IntPtr buffer = IntPtr.Zero;
            Int32 bytes = 0;
            try
            {
                if (!WTSQuerySessionInformation(server, sessionId, infoClass, out buffer, out bytes) || buffer == IntPtr.Zero || bytes < 2)
                    return 0;
                return unchecked((UInt16)Marshal.ReadInt16(buffer));
            }
            finally
            {
                if (buffer != IntPtr.Zero) WTSFreeMemory(buffer);
            }
        }

        private static string QueryAddress(IntPtr server, Int32 sessionId)
        {
            IntPtr buffer = IntPtr.Zero;
            Int32 bytes = 0;
            try
            {
                if (!WTSQuerySessionInformation(server, sessionId, WTS_INFO_CLASS.ClientAddress, out buffer, out bytes) || buffer == IntPtr.Zero)
                    return null;
                WTS_CLIENT_ADDRESS address = (WTS_CLIENT_ADDRESS)Marshal.PtrToStructure(buffer, typeof(WTS_CLIENT_ADDRESS));
                if (address.AddressFamily == 2 && address.Address != null && address.Address.Length >= 6)
                    return new IPAddress(new byte[] { address.Address[2], address.Address[3], address.Address[4], address.Address[5] }).ToString();
                return null;
            }
            finally
            {
                if (buffer != IntPtr.Zero) WTSFreeMemory(buffer);
            }
        }

        private static DateTime? ToLocalTime(Int64 fileTime)
        {
            if (fileTime <= 0) return null;
            try { return DateTime.FromFileTimeUtc(fileTime).ToLocalTime(); }
            catch (ArgumentOutOfRangeException) { return null; }
        }

        // Fills LogonTime and IdleTime when the server returns WTSSessionInfo. Idle time is
        // measured from the last input, or from the disconnect when no input time is known.
        private static void QueryTimes(IntPtr server, WtsSessionRecord record)
        {
            IntPtr buffer = IntPtr.Zero;
            Int32 bytes = 0;
            try
            {
                if (!WTSQuerySessionInformation(server, record.SessionId, WTS_INFO_CLASS.SessionInfo, out buffer, out bytes) ||
                    buffer == IntPtr.Zero || bytes < Marshal.SizeOf(typeof(WTS_INFO)))
                    return;
                WTS_INFO info = (WTS_INFO)Marshal.PtrToStructure(buffer, typeof(WTS_INFO));
                record.LogonTime = ToLocalTime(info.LogonTime);
                Int64 idleStart = info.LastInputTime > 0 ? info.LastInputTime : info.DisconnectTime;
                if (info.State != WTS_CONNECTSTATE_CLASS.Disconnected && info.LastInputTime <= 0) idleStart = 0;
                if (idleStart > 0 && info.CurrentTime >= idleStart)
                    record.IdleTime = TimeSpan.FromTicks(info.CurrentTime - idleStart);
            }
            finally
            {
                if (buffer != IntPtr.Zero) WTSFreeMemory(buffer);
            }
        }

        // Runs the enumeration on a worker thread and gives up after the timeout, so a blocked
        // RPC call to an unreachable computer cannot hold the caller. The abandoned call ends
        // on its own when the RPC runtime returns.
        public static WtsSessionRecord[] Enumerate(string computerName, bool localComputer, Int32 timeoutMilliseconds)
        {
            if (timeoutMilliseconds <= 0) return Enumerate(computerName, localComputer);
            Task<WtsSessionRecord[]> task = Task.Factory.StartNew<WtsSessionRecord[]>(
                delegate { return Enumerate(computerName, localComputer); }, TaskCreationOptions.LongRunning);
            bool completed;
            try
            {
                completed = task.Wait(timeoutMilliseconds);
            }
            catch (AggregateException failure)
            {
                Exception inner = failure.InnerException ?? failure;
                throw new InvalidOperationException(inner.Message, inner);
            }
            if (!completed)
            {
                // Observe a later failure of the abandoned call so it is never unobserved.
                task.ContinueWith(delegate(Task<WtsSessionRecord[]> finished) { Exception ignored = finished.Exception; },
                    TaskContinuationOptions.OnlyOnFaulted);
                throw new TimeoutException(String.Format(
                    "Session enumeration on {0} did not answer within {1} seconds.",
                    computerName, Math.Max(1, timeoutMilliseconds / 1000)));
            }
            return task.Result;
        }

        public static WtsSessionRecord[] Enumerate(string computerName, bool localComputer)
        {
            IntPtr server = IntPtr.Zero;
            bool closeServer = false;
            IntPtr buffer = IntPtr.Zero;
            Int32 count = 0;
            try
            {
                if (!localComputer)
                {
                    server = WTSOpenServer(computerName);
                    if (server == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error());
                    closeServer = true;
                }
                if (!WTSEnumerateSessions(server, 0, 1, out buffer, out count))
                    throw new Win32Exception(Marshal.GetLastWin32Error());

                List<WtsSessionRecord> records = new List<WtsSessionRecord>();
                Int32 size = Marshal.SizeOf(typeof(WTS_SESSION_INFO));
                Int64 current = buffer.ToInt64();
                for (Int32 index = 0; index < count; index++)
                {
                    WTS_SESSION_INFO item = (WTS_SESSION_INFO)Marshal.PtrToStructure(new IntPtr(current), typeof(WTS_SESSION_INFO));
                    WtsSessionRecord record = new WtsSessionRecord
                    {
                        SessionId = item.SessionID,
                        SessionName = item.pWinStationName == IntPtr.Zero ? null : Marshal.PtrToStringUni(item.pWinStationName),
                        State = item.State.ToString(),
                        UserName = QueryString(server, item.SessionID, WTS_INFO_CLASS.UserName),
                        DomainName = QueryString(server, item.SessionID, WTS_INFO_CLASS.DomainName),
                        ClientName = QueryString(server, item.SessionID, WTS_INFO_CLASS.ClientName),
                        ClientAddress = QueryAddress(server, item.SessionID),
                        ProtocolType = QueryUInt16(server, item.SessionID, WTS_INFO_CLASS.ClientProtocolType)
                    };
                    if (!String.IsNullOrEmpty(record.UserName)) QueryTimes(server, record);
                    records.Add(record);
                    current += size;
                }
                return records.ToArray();
            }
            finally
            {
                if (buffer != IntPtr.Zero) WTSFreeMemory(buffer);
                if (closeServer) WTSCloseServer(server);
            }
        }
    }
}
'@

    Add-Type -TypeDefinition $source -Language CSharp -ErrorAction Stop
}
