// Small replacements for System.Runtime.WindowsRuntime's await and IBuffer helpers.
// That assembly needs the SDK's unified Windows.winmd to compile against, which is
// not installed with Windows, so the program carries its own versions instead.

using System;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Windows.Foundation;
using Windows.Storage.Streams;

namespace JoyCon2Compat
{
    public static class WinRt
    {
        public static Task<T> AsTask<T>(this IAsyncOperation<T> op)
        {
            var tcs = new TaskCompletionSource<T>();
            op.Completed = (o, status) =>
            {
                try
                {
                    if (status == AsyncStatus.Completed) tcs.TrySetResult(o.GetResults());
                    else if (status == AsyncStatus.Canceled) tcs.TrySetCanceled();
                    else tcs.TrySetException(o.ErrorCode ?? new Exception("WinRT operation failed"));
                }
                catch (Exception ex)
                {
                    tcs.TrySetException(ex);
                }
            };
            return tcs.Task;
        }

        public static TaskAwaiter<T> GetAwaiter<T>(this IAsyncOperation<T> op)
        {
            return op.AsTask().GetAwaiter();
        }

        [ComImport, Guid("905a0fef-bc53-11df-8c49-001e4fc686da"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IBufferByteAccess
        {
            IntPtr Buffer();
        }

        static volatile bool directAccessFailed;

        public static byte[] ToBytes(this IBuffer buffer)
        {
            var bytes = new byte[buffer.Length];
            if (bytes.Length == 0) return bytes;
            // Copies straight out of the buffer's memory. This runs for every input report, and is much
            // cheaper than creating a DataReader each time.
            if (!directAccessFailed)
            {
                try
                {
                    var access = buffer as IBufferByteAccess;
                    if (access != null)
                    {
                        Marshal.Copy(access.Buffer(), bytes, 0, bytes.Length);
                        return bytes;
                    }
                }
                catch (Exception) { }
                directAccessFailed = true;
            }
            using (var reader = DataReader.FromBuffer(buffer)) reader.ReadBytes(bytes);
            return bytes;
        }

        public static IBuffer ToBuffer(this byte[] bytes)
        {
            using (var writer = new DataWriter())
            {
                writer.WriteBytes(bytes);
                return writer.DetachBuffer();
            }
        }
    }
}
