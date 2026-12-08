namespace RemObjects.InternetPack
{
	#if !ECHOES
	public class Socket : Object, IDisposable
	{
		#if island
		private RemObjects.Elements.System.Socket fIslandSocket;
		private EndPoint fLocalEndPointOverride;
		private EndPoint fRemoteEndPointOverride;
		public const Int32 FIONREAD = 1074004095;
		#elif cooper
		private java.net.Socket fHandle;
		private java.net.ServerSocket fServerHandle;
		private java.net.DatagramSocket fDgramHandle;
		private bool fIsServer = false;
		private java.io.InputStream fSocketInput;
		private java.io.OutputStream fSocketOutput;
		private java.net.InetSocketAddress fSocketAddress;
		#elif posix || toffee || darwin
		private int fHandle;
		public const Int32 FIONREAD = 1074004095;
		#else
		private rtl.SOCKET fHandle;
		#endif

		private List<Thread> fPendingAsyncOps;
		private volatile Int32 fIsClosing;
		#if cooper || toffee
		private readonly Object fMonitor = new Object();
		#else
		private readonly Monitor fMonitor = new Monitor();
		#endif

		private void AddAsyncOp(Thread op)
		{
			lock(this.fMonitor)
			{
				if (fPendingAsyncOps == null)
					fPendingAsyncOps = new List<Thread>();

				fPendingAsyncOps.Add(op);
			}
		}

		private void ClearAsyncOps()
		{
			#if island
			// Pending native operations complete after shutdown; each removes itself.
			#else
			foreach(var lThread in fPendingAsyncOps)
			{
				if (lThread.IsAlive)
				{
					lThread.Abort();
				}
			}

			lock(fMonitor);
			{
				fPendingAsyncOps.RemoveAll();
			}
			#endif
		}

		private void RemoveOp(Thread op)
		{
			lock(fMonitor)
			{
				fPendingAsyncOps.Remove(op);
			}
		}

		public Boolean Connected { get; set; }

		public Socket(AddressFamily addressFamily, SocketType socketType, ProtocolType protocolType)
		{
			#if island
			AddressFamily = addressFamily;
			SocketType = socketType;
			ProtocolType = protocolType;
			try
			{
				fIslandSocket = new RemObjects.Elements.System.Socket((RemObjects.Elements.System.AddressFamily)addressFamily, (RemObjects.Elements.System.SocketType)socketType, (RemObjects.Elements.System.ProtocolType)protocolType);
			}
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			AddressFamily = addressFamily;
			SocketType = socketType;
			ProtocolType = protocolType;
			#if cooper
			if ((AddressFamily != AddressFamily.InterNetwork) && (AddressFamily != AddressFamily.InterNetworkV6))
				throw new Exception("Address family not supported on current platform");

			switch(SocketType)
			{
				case SocketType.Stream:
					fHandle = new java.net.Socket();
					break;

				case SocketType.Dgram:
					fDgramHandle = new java.net.DatagramSocket();
					break;

				default:
					throw new Exception("Socket type not supported on current platform");
			}
			#else
			#if posix || toffee || darwin
			fHandle = rtl.socket((rtl.int32_t)addressFamily, (rtl.int32_t)socketType, (rtl.int32_t)protocolType);
			#else
			fHandle = rtl.__Global.socket((rtl.INT)addressFamily, (rtl.INT)socketType, (rtl.INT)protocolType);
			#endif

			if (fHandle < 0)
				throw new Exception("Error creating socket");
			#endif
			#endif
		}

		#if island
		private Socket(RemObjects.Elements.System.Socket socket)
		{
			fIslandSocket = socket;
			AddressFamily = (AddressFamily)socket.AddressFamily;
			SocketType = (SocketType)socket.SocketType;
			ProtocolType = (ProtocolType)socket.ProtocolType;
			Connected = socket.Connected;
		}

		internal static RemObjects.Elements.System.IPAddress ToIslandAddress(IPAddress address)
		{
			if (address.AddressFamily == AddressFamily.InterNetworkV6)
				return new RemObjects.Elements.System.IPAddress(address.GetAddressBytes(), address.ScopeId);
			return new RemObjects.Elements.System.IPAddress(address.GetAddressBytes());
		}

		internal static IPAddress FromIslandAddress(RemObjects.Elements.System.IPAddress address)
		{
			if (address.AddressFamily == RemObjects.Elements.System.AddressFamily.InterNetworkV6)
				return new IPAddress(address.GetAddressBytes(), address.ScopeId);
			return new IPAddress(address.GetAddressBytes());
		}

		private static RemObjects.Elements.System.IPEndPoint ToIslandEndPoint(EndPoint endpoint)
		{
			var ip = (IPEndPoint)endpoint;
			return new RemObjects.Elements.System.IPEndPoint(ip.Address == null ? new RemObjects.Elements.System.IPAddress(0) : ToIslandAddress(ip.Address), ip.Port);
		}

		private static EndPoint FromIslandEndPoint(RemObjects.Elements.System.EndPoint endpoint)
		{
			var ip = (RemObjects.Elements.System.IPEndPoint)endpoint;
			return new IPEndPoint(FromIslandAddress(ip.Address), ip.Port);
		}
		#elif cooper
		private Socket(java.net.Socket handle)
		{
			fHandle = handle;
			fSocketInput = fHandle.getInputStream();
			fSocketOutput = fHandle.getOutputStream();
		}
		#elif posix || toffee || darwin
		private Socket(int handle)
		{
			fHandle = handle;
		}
		#else
		private Socket(rtl.SOCKET handle)
		{
			fHandle = handle;
		}
		#endif

		static Socket()
		{
			#if windows
			rtl.WSADATA data;
			rtl.WSAStartup(rtl.WINSOCK_VERSION, &data);
			#endif
		}

		public Socket Accept()
		{
			#if island
			try { return new Socket(fIslandSocket.Accept()); }
			catch (RemObjects.Elements.System.SocketAcceptInterruptedException) { throw new SocketAcceptInterruptedException(); }
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			#if cooper
			try
			{
				var lSocket = fServerHandle.accept();
				var lNewSocket = new Socket(lSocket);
				lNewSocket.Connected = true;
				return lNewSocket;
			}
			catch (java.io.IOException e)
			{
				if (fIsClosing != 0)
					throw new SocketAcceptInterruptedException();

				throw new SocketException("Socket accept failed.", e);
			}
			#elseif darwin || android
			rtl.__struct_sockaddr* lSockAddr = null;
			//rtl.__SOCKADDR_ARG lSockAddr;
			//lSockAddr.__sockaddr__ = null;
			var lSocket = rtl.accept(fHandle, lSockAddr, null);
			if (lSocket == -1)
			{
				if (fIsClosing != 0)
					throw new SocketAcceptInterruptedException();

				throw new SocketException(GetLastSocketError());
			}

			#elseif posix
			rtl.__SOCKADDR_ARG lSockAddr;
			lSockAddr.__sockaddr__ = null;
			var lSocket = rtl.accept(fHandle, lSockAddr, null);
			if (lSocket == -1)
			{
				if (fIsClosing != 0)
					throw new SocketAcceptInterruptedException();

				throw new SocketException(GetLastSocketError());
			}
			#else
			var lSocket = rtl.accept(fHandle, null, null);
			if (lSocket < 0)
			{
				if (fIsClosing != 0)
					throw new SocketAcceptInterruptedException();

				throw new SocketException(GetLastSocketError());
			}
			#endif

			#if !cooper
			var lNewSocket = new Socket(lSocket);
			#if toffee
			lNewSocket.LocalEndPoint = lNewSocket.ReadIPv4EndPoint(false);
			lNewSocket.RemoteEndPoint = lNewSocket.ReadIPv4EndPoint(true);
			#endif
			lNewSocket.Connected = true;
			return lNewSocket;
			#endif
			#endif
		}

		#if toffee
		private IPEndPoint ReadIPv4EndPoint(Boolean peer)
		{
			rtl.__struct_sockaddr_in address;
			rtl.socklen_t size = (rtl.socklen_t)sizeof(rtl.__struct_sockaddr_in);
			void *lPointer = &address;
			var status = peer ? rtl.getpeername(fHandle, (rtl.__struct_sockaddr *)lPointer, &size) : rtl.getsockname(fHandle, (rtl.__struct_sockaddr *)lPointer, &size);
			if (status != 0 || address.sin_family != (int)AddressFamily.InterNetwork)
				return null;
			return new IPEndPoint(new IPAddress((Int64)address.sin_addr.s_addr), htons(address.sin_port));
		}
		#endif

		public IAsyncResult BeginAccept(Socket acceptSocket, Int32 receiveSize, AsyncCallback callback, Object state)
		{
			var lResult = new AsyncResult(state);
			lResult.AcceptSocket = acceptSocket;
			lResult.NBytes = receiveSize;

			var lThread = new Thread(() =>
			{
				#if !island
				lResult.AsyncWaitHandle.WaitOne();
				#endif
				try
				{
					if (lResult.AcceptSocket != null)
						lResult.AcceptedSocket = acceptSocket.Accept();
					else
						lResult.AcceptedSocket = Accept();

					if (receiveSize < 0)
						throw new Exception("Bad receiveSize value:" + receiveSize.ToString() + " in BeginAccept call");

					if (receiveSize > 0)
					{
						lResult.Buffer = new byte[receiveSize];
						#if island
						lResult.NBytes = lResult.AcceptedSocket.Receive(lResult.Buffer, receiveSize, SocketFlags.None);
						#else
						lResult.NBytes = Receive(lResult.Buffer, receiveSize, SocketFlags.None);
						#endif
					}
				}
				catch(Exception lCurrent)
				{
					lResult.DelayedException = lCurrent;
				}

				RemoveOp((Thread)lResult.Data);
				lResult.IsCompleted = true;
				(lResult.AsyncWaitHandle as EventWaitHandle).Set();
				#if island
				if (callback != null)
					callback(lResult);
				#else
				callback(lResult);
				#endif
			});
			AddAsyncOp(lThread);
			lResult.Data = lThread;
			lThread.Start();

			return lResult;
		}

		public IAsyncResult BeginAccept(Int32 receiveSize, AsyncCallback callback, Object state)
		{
			return BeginAccept(null, receiveSize, callback, state);
		}

		public IAsyncResult BeginAccept(AsyncCallback callback, Object state)
		{
			return BeginAccept(null, 0, callback, state);
		}

		   public Socket EndAccept(out Byte[] buffer, out Int32 bytesTransferred, IAsyncResult asyncResult)
		{
			AsyncResult lResult = asyncResult as AsyncResult;

			CheckAsyncTerminate(asyncResult);
			CheckAsyncException(asyncResult);

			buffer = lResult.Buffer;
			bytesTransferred = lResult.NBytes;

			return lResult.AcceptedSocket;
		}

		public Socket EndAccept(out Byte[] buffer, IAsyncResult asyncResult)
		{
			int lBytes;
			return EndAccept(out buffer, out lBytes, asyncResult);
		}

		public Socket EndAccept(IAsyncResult result)
		{
			int lBytes;
			byte [] lBuffer;

			return EndAccept(out lBuffer, out lBytes, result);
		}

		public void Bind(EndPoint local_end)
		{
			#if island
			try
			{
				fIslandSocket.Bind(ToIslandEndPoint(local_end));
			}
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			var lEndPoint = (IPEndPoint)local_end;
			if (lEndPoint.Address == null)
				lEndPoint = new IPEndPoint(IPAddress.Parse("0.0.0.0"), lEndPoint.Port);
			#if cooper
			var lAddress = java.net.InetAddress.getByAddress(lEndPoint.Address.GetAddressBytes());
			fSocketAddress = new java.net.InetSocketAddress(lAddress, lEndPoint.Port);
			fIsServer = true;
			fServerHandle = new java.net.ServerSocket();
			#else
			void *lPointer;
			int lSize;
			#if posix || toffee || darwin
			rtl.__struct_sockaddr_in lIPv4;
			rtl.__struct_sockaddr_in6 lIPv6;
			#if posix && !darwin && !android
			rtl.__CONST_SOCKADDR_ARG lSockAddr;
			#endif
			#else
			rtl.SOCKADDR_IN lIPv4;
			sockaddr_in6 lIPv6;
			#endif

			IPEndPointToNative(lEndPoint, out lIPv4, out lIPv6, out lPointer, out lSize);
			#if posix && !darwin && !android
			lSockAddr.__sockaddr__ = (rtl.__struct_sockaddr *) lPointer;
			lSockAddr.__sockaddr_in__ = (rtl.__struct_sockaddr_in *) lPointer;
			if (rtl.__Global.bind(fHandle, lSockAddr, lSize) != 0)
				throw new Exception("Error calling bind function");
			#elif toffee || darwin || android
			if (rtl.bind(fHandle, (rtl.__struct_sockaddr *)lPointer, lSize) != 0)
				throw new Exception("Error calling bind function");
			#elif island && windows
			if (rtl.bind(fHandle, lPointer, lSize) != 0)
				throw new Exception("Error calling bind function");
			#else
				throw new Exception("Error calling bind function");
			#endif
			#endif
			#if toffee
			// bind(port: 0) chooses an ephemeral port; report the kernel's actual endpoint.
			if (lEndPoint.Port == 0)
			{
				rtl.socklen_t lBoundSize = (rtl.socklen_t)lSize;
				if (rtl.getsockname(fHandle, (rtl.__struct_sockaddr *)lPointer, &lBoundSize) != 0)
					throw new Exception("Error reading bound socket endpoint");
				lEndPoint.Port = htons(lEndPoint.AddressFamily == AddressFamily.InterNetworkV6 ? lIPv6.sin6_port : lIPv4.sin_port);
			}
			#endif
			LocalEndPoint = lEndPoint;
			#endif
		}

		#if toffee
		private int htons(int port)
		{
			#if darwin
			return (UInt16)((((UInt16)(port) & 0xff00) >> 8) | (((UInt16)(port) & 0x00ff) << 8));
			#else
			return (UInt16)((((UInt16)(port) & 0xff00) >> 8) | (((rtl.uint16_t)(port) & 0x00ff) << 8));
			#endif
		}
		#endif

		#if !cooper && !island
		#if posix || toffee || darwin
		private void IPEndPointToNative(IPEndPoint endPoint, out rtl.__struct_sockaddr_in lIPv4, out rtl.__struct_sockaddr_in6 lIPv6, out void *ipPointer, out int ipSize)
		{
			switch (endPoint.AddressFamily)
			{
				case AddressFamily.InterNetworkV6:
					lIPv6.sin6_family = AddressFamily.InterNetworkV6;
					#if toffee || darwin
					lIPv6.sin6_port = htons(endPoint.Port);
					#else
					lIPv6.sin6_port = rtl.htons(endPoint.Port);
					#endif
					lIPv6.sin6_scope_id = endPoint.Address.ScopeId;
					var lBytes = endPoint.Address.GetAddressBytes();
					for (int i = 0; i < 16; i++)
						#if toffee || darwin
						lIPv6.sin6_addr.__u6_addr.__u6_addr8[i] = lBytes[i];
						#elif posix && !android
						lIPv6.sin6_addr.__in6_u.__u6_addr8[i] = lBytes[i];
						#elif android
						lIPv6.sin6_addr.in6_u.u6_addr8[i] = lBytes[i];
						#endif
					ipPointer = &lIPv6;
					ipSize = sizeof(rtl.__struct_sockaddr_in6);
					break;

				default:
					lIPv4.sin_family = AddressFamily.InterNetwork;
					#if toffee || darwin
					lIPv4.sin_port = htons(endPoint.Port);
					#else
					lIPv4.sin_port = rtl.htons(endPoint.Port);
					#endif

					lIPv4.sin_addr.s_addr = endPoint.Address.Address;
					ipSize = sizeof(rtl.__struct_sockaddr_in);
					ipPointer = &lIPv4;
					break;
			}

		}
		#else
		private void IPEndPointToNative(IPEndPoint endPoint, out rtl.SOCKADDR_IN lIPv4, out sockaddr_in6 lIPv6, out void *ipPointer, out int ipSize)
		{
			switch (endPoint.AddressFamily)
			{
				case AddressFamily.InterNetworkV6:
					lIPv6.sin6_family = AddressFamily.InterNetworkV6;
					lIPv6.sin6_port = rtl.htons(endPoint.Port);
					lIPv6.sin6_scope_id = endPoint.Address.ScopeId;
					var lBytes = endPoint.Address.GetAddressBytes();
					for (int i = 0; i < 16; i++)
						lIPv6.sin6_addr.u.Byte[i] = lBytes[i];
					ipPointer = &lIPv6;
					ipSize = sizeof(sockaddr_in6);
					break;

				default:
					lIPv4.sin_family = AddressFamily.InterNetwork;
					lIPv4.sin_port = rtl.htons(endPoint.Port);
					lIPv4.sin_addr.S_un.S_addr = endPoint.Address.Address;
					ipSize = sizeof(rtl.SOCKADDR_IN);
					ipPointer = &lIPv4;
					break;
			}

		}
		#endif
		#endif

		public void Connect(EndPoint remoteEP)
		{
			#if island
			try
			{
				fIslandSocket.Connect(ToIslandEndPoint(remoteEP));
				Connected = true;
			}
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			var lEndPoint = (IPEndPoint)remoteEP;
			#if cooper
			var lAddress = java.net.InetAddress.getByAddress(lEndPoint.Address.GetAddressBytes());
			fHandle = new java.net.Socket(lAddress, lEndPoint.Port);
			fSocketInput = fHandle.getInputStream();
			fSocketOutput = fHandle.getOutputStream();
			#else
			void *lPointer;
			int lSize;
			#if posix || toffee || darwin || android
			rtl.__struct_sockaddr_in lIPv4;
			rtl.__struct_sockaddr_in6 lIPv6;
			#if posix && !darwin && !android
			rtl.__CONST_SOCKADDR_ARG lSockAddr;
			#else
			rtl.__struct_sockaddr lSockAddr;
			#endif
			#else
			rtl.SOCKADDR_IN lIPv4;
			sockaddr_in6 lIPv6;
			#endif


			IPEndPointToNative(lEndPoint, out lIPv4, out lIPv6, out lPointer, out lSize);
			var lRes = 0;
			#if posix && !darwin && !android
			lSockAddr.__sockaddr__ = (rtl.__struct_sockaddr *) lPointer;
			lRes = rtl.connect(fHandle, lSockAddr, lSize);
			#elif toffee || darwin || android
			lRes = rtl.connect(fHandle, (rtl.__struct_sockaddr *)lPointer, lSize);
			#else
			lRes = rtl.connect(fHandle, lPointer, lSize);
			#endif
			if (lRes != 0)
				throw new Exception("Error connecting socket");
			#endif

			Connected = true;
			#endif
		}

		public void Connect(String host, Int32 port)
		{
			var lHost = Dns.DnsLookup.ResolveAll(host);
			Connect(lHost, port);
		}

		public void Connect(IPAddress[] addresses, Int32 port)
		{
			IPEndPoint lEndPoint;
			Exception lEx = null;
			foreach(IPAddress lAddress in addresses)
			{
				lEndPoint = new IPEndPoint(lAddress, port);
				try
				{
					Connect(lEndPoint);
					lEx = null;
					break;
				}
				catch(Exception lCurrent)
				{
					lEx = lCurrent;
				}
			}

			if (lEx != null)
				throw lEx;

			if (!Connected)
				throw new Exception("Error connecting socket");
		}

		public void Connect(IPAddress address, Int32 port)
		{
			var lEndPoint = new IPEndPoint(address, port);
			Connect(lEndPoint);
		}

		public IAsyncResult BeginConnect(IPAddress[] addresses, Int32 port, AsyncCallback callback, Object state)
		{
			IPEndPoint lEndPoint;
			var lResult = new AsyncResult(state);

			var lThread = new Thread(() =>
			{
				#if !island
				lResult.AsyncWaitHandle.WaitOne();
				#endif
				foreach(IPAddress lAddress in addresses)
				{
					lEndPoint = new IPEndPoint(lAddress, port);
					try
					{
						Connect(lEndPoint);
						lResult.DelayedException = null;
						break;
					}
					catch(Exception lCurrent)
					{
						lResult.DelayedException = lCurrent;
					}
				}

				RemoveOp((Thread)lResult.Data);
				lResult.IsCompleted = true;
				(lResult.AsyncWaitHandle as EventWaitHandle).Set();
				#if island
				if (callback != null)
					callback(lResult);
				#else
				callback(lResult);
				#endif
			});
			AddAsyncOp(lThread);
			lResult.Data = lThread;
			lThread.Start();

			return lResult;
		}

		public IAsyncResult BeginConnect(EndPoint end_point, AsyncCallback callback, Object state)
		{
			var lIPEndPoint = (IPEndPoint)end_point;
			return BeginConnect(new IPAddress[] {lIPEndPoint.Address}, lIPEndPoint.Port, callback, state);
		}

		public IAsyncResult BeginConnect(String host, Int32 port, AsyncCallback callback, Object state)
		{
			var lHost = Dns.DnsLookup.ResolveAll(host);
			return BeginConnect(lHost, port, callback, state);

			//var lAddress = IPAddress.Parse(host);
			//return BeginConnect(new IPEndPoint(lAddress, port), callback, state);
		}

		public IAsyncResult BeginConnect(IPAddress address, Int32 port, AsyncCallback callback, Object state)
		{
			var lEndPoint = new IPEndPoint(address, port);
			return BeginConnect(lEndPoint, callback, state);
		}

		public void EndConnect(IAsyncResult result)
		{
			CheckAsyncTerminate(result);
			CheckAsyncException(result);
		}

		private void CheckAsyncException(IAsyncResult result)
		{
			var lAsyncResult = (AsyncResult)result;

			if (lAsyncResult.DelayedException != null)
				throw lAsyncResult.DelayedException;
		}

		private void CheckAsyncTerminate(IAsyncResult result)
		{
			if (!result.IsCompleted)
			{
				result.AsyncWaitHandle.WaitOne();
				(result.AsyncWaitHandle as EventWaitHandle).Set();
			}
		}

		public void Disconnect(Boolean reuseSocket)
		{
			Dispose();
		}

		public IAsyncResult BeginDisconnect(Boolean reuseSocket, AsyncCallback callback, Object state)
		{
			var lResult = new AsyncResult(state);
			var lThread = new Thread(() =>
			{
				#if !island
				lResult.AsyncWaitHandle.WaitOne();
				#endif
				#if island
				try { Disconnect(reuseSocket); }
				catch (Exception e) { lResult.DelayedException = e; }
				#else
				Disconnect(reuseSocket);
				#endif
				lResult.IsCompleted = true;
				ClearAsyncOps();
				(lResult.AsyncWaitHandle as EventWaitHandle).Set();
				#if island
				if (callback != null)
					callback(lResult);
				#else
				callback(lResult);
				#endif
			});
			lThread.Start();

			return lResult;
		}

		public void EndDisconnect(IAsyncResult asyncResult)
		{
			CheckAsyncTerminate(asyncResult);
			CheckAsyncException(asyncResult);
		}

		public void Listen(Int32 backlog)
		{
			#if island
			try
			{
				fIslandSocket.Listen(backlog);
			}
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			#if cooper
			fServerHandle.bind(fSocketAddress, backlog);
			#else
			if (rtl.listen(fHandle, backlog) != 0)
				throw new Exception("Error calling to listen function");
			#endif
			#endif
		}

		public Int32 Receive(Byte[] buffer, Int32 offset, Int32 size, SocketFlags flags)
		{
			#if island
			try
			{
				return fIslandSocket.Receive(buffer, offset, size, (RemObjects.Elements.System.SocketFlags)flags);
			}
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			#if cooper
			if (fSocketInput == null)
				throw new Exception("Socket is not connected");
			return fSocketInput.read(buffer, offset, size);
			#else
			void *lPointer;
			lPointer = &buffer[0];
			return rtl.recv(fHandle, (AnsiChar *)lPointer, size, (int)flags);
			#endif
			#endif
		}

		public Int32 Receive(Byte[] buffer, Int32 size, SocketFlags flags)
		{
			return Receive(buffer, 0, size, flags);
		}

		public Int32 Receive(Byte[] buffer, SocketFlags flags)
		{
			return Receive(buffer, 0, length(buffer), flags);
		}

		public Int32 Receive(Byte[] buffer)
		{
			return Receive(buffer, 0, length(buffer), SocketFlags.None);
		}

		public IAsyncResult BeginReceive(Byte[] buffer, Int32 offset, Int32 size, SocketFlags flags, out SocketError error, AsyncCallback callback, Object state)
		{
			error = default(SocketError);
			var lResult = new AsyncResult(state);
			lResult.Error = error;

			var lThread = new Thread(() =>
			{
				#if !island
				lResult.AsyncWaitHandle.WaitOne();
				#endif
				try
				{
					lResult.NBytes = Receive(buffer, offset, size, flags);
				}
				catch(Exception lCurrent)
				{
					#if island
					lResult.DelayedException = lCurrent;
					#else
					if (lResult.Error == SocketError.NoValue)
						lResult.DelayedException = lCurrent;
					#endif

					lResult.Error = SocketError.SocketError;
				}

				RemoveOp((Thread)lResult.Data);
				lResult.IsCompleted = true;
				(lResult.AsyncWaitHandle as EventWaitHandle).Set();
				#if island
				if (callback != null)
					callback(lResult);
				#else
				callback(lResult);
				#endif
			});
			AddAsyncOp(lThread);
			lResult.Data = lThread;
			lThread.Start();

			return lResult;
		}

		public IAsyncResult BeginReceive(Byte[] buffer, Int32 offset, Int32 size, SocketFlags socket_flags, AsyncCallback callback, Object state)
		{
			SocketError lError = SocketError.NoValue;

			return BeginReceive(buffer, offset, size, socket_flags, out lError, callback, state);
		}

		public Int32 EndReceive(IAsyncResult asyncResult, out SocketError errorCode)
		{
			AsyncResult lResult = asyncResult as AsyncResult;

			CheckAsyncTerminate(asyncResult);
			CheckAsyncException(asyncResult);
			errorCode = lResult.Error;

			return lResult.NBytes;
		}

		public Int32 EndReceive(IAsyncResult result)
		{
			SocketError lError;

			return EndReceive(result, out lError);
		}

		public Int32 Send(Byte[] buf, Int32 offset, Int32 size, SocketFlags flags)
		{
			#if island
			try
			{
				return fIslandSocket.Send(buf, offset, size, (RemObjects.Elements.System.SocketFlags)flags);
			}
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			#if cooper
			if (fSocketOutput == null)
				throw new Exception("Socket is not connected");
			try
			{
				fSocketOutput.write(buf, offset, size);
			}
			catch (java.io.IOException e)
			{
				throw new SocketException("Socket send failed.", e);
			}
			return size;
			#else
			void *lPointer;
			lPointer = &buf[offset];
			var lResult = rtl.send(fHandle, (AnsiChar *)lPointer, size, (int)flags);
			if (lResult < 0)
			{
				var lError = GetLastSocketError();
				throw new SocketException(lError);
			}
			return lResult;
			#endif
			#endif
		}

		public Int32 Send(Byte[] buf, Int32 size, SocketFlags flags)
		{
			return Send(buf, 0, size, flags);
		}

		public Int32 Send(Byte[] buf, SocketFlags flags)
		{
			return Send(buf, 0, length(buf), flags);
		}

		public Int32 Send(Byte[] buf)
		{
			return Send(buf, 0, length(buf), SocketFlags.None);
		}

		#if !cooper && !island
		private static Int32 GetLastSocketError()
		{
			#if windows
			return rtl.WSAGetLastError();
			#else
			return rtl.errno;
			#endif
		}
		#endif

		public IAsyncResult BeginSend(Byte[] buffer, Int32 offset, Int32 size, SocketFlags socketFlags, out SocketError errorCode, AsyncCallback callback, Object state)
		{
			errorCode = default(SocketError);
			var lResult = new AsyncResult(state);
			lResult.Error = errorCode;

			var lThread = new Thread(() =>
			{
				#if !island
				lResult.AsyncWaitHandle.WaitOne();
				#endif
				try
				{
					lResult.NBytes = Send(buffer, offset, size, socketFlags);
				}
				catch(Exception lCurrent)
				{
					#if island
					lResult.DelayedException = lCurrent;
					#else
					if (lResult.Error == SocketError.NoValue)
						lResult.DelayedException = lCurrent;
					#endif

					lResult.Error = SocketError.SocketError;
				}

				RemoveOp((Thread)lResult.Data);
				lResult.IsCompleted = true;
				(lResult.AsyncWaitHandle as EventWaitHandle).Set();
				#if island
				if (callback != null)
					callback(lResult);
				#else
				callback(lResult);
				#endif
			});
			AddAsyncOp(lThread);
			lResult.Data = lThread;
			lThread.Start();

			return lResult;
		}

		public IAsyncResult BeginSend(Byte[] buffer, Int32 offset, Int32 size, SocketFlags socket_flags, AsyncCallback callback, Object state)
		{
			SocketError lError = SocketError.NoValue;
			return BeginSend(buffer, offset, size, socket_flags, out lError, callback, state);
		}

		public Int32 EndSend(IAsyncResult asyncResult, out SocketError errorCode)
		{
			AsyncResult lResult = asyncResult as AsyncResult;

			CheckAsyncTerminate(asyncResult);
			CheckAsyncException(asyncResult);
			errorCode = lResult.Error;

			return lResult.NBytes;
		}

		public Int32 EndSend(IAsyncResult result)
		{
			SocketError lError = SocketError.SocketError;
			return EndSend(result, out lError);
		}

		#if cooper
		private void InternalSetSocketOption(SocketOptionLevel optionLevel, SocketOptionName optionName, Int32 optionValue)
		{
			switch(optionName)
			{
				case SocketOptionName.ReuseAddress:
					if (fIsServer)
						fServerHandle.setReuseAddress((bool)optionValue);
					else
						fHandle.setReuseAddress((bool)optionValue);
					break;

				case SocketOptionName.KeepAlive:
					fHandle.setKeepAlive((bool)optionValue);
					break;

				case SocketOptionName.DontLinger:
					fHandle.setSoLinger(false, 0);
					break;

				case SocketOptionName.OutOfBandInline:
					fHandle.setOOBInline((bool)optionValue);
					break;

				case SocketOptionName.SendBuffer:
					fHandle.setSendBufferSize(optionValue);
					break;

				case SocketOptionName.ReceiveBuffer:
					if (fIsServer)
						fServerHandle.setReceiveBufferSize(optionValue);
					else
						fHandle.setReceiveBufferSize(optionValue);
					break;

				case SocketOptionName.NoDelay:
					fHandle.setTcpNoDelay((bool)optionValue);
					break;

				case SocketOptionName.SendTimeout:
				case SocketOptionName.ReceiveTimeout:
					if (fIsServer)
						fServerHandle.setSoTimeout(optionValue);
					else
						fHandle.setSoTimeout(optionValue);
					break;
			}
		}
		#elif !island
		private void InternalSetSocketOption(SocketOptionLevel optionLevel, SocketOptionName optionName, void *optionValue, Int32 optionValueLength)
		{
			if (rtl.setsockopt(fHandle, (int)optionLevel, (int)optionName, (AnsiChar *)optionValue, optionValueLength) != 0)
				throw new Exception("Can not change socket option");
		}
		#endif

		public void SetSocketOption(SocketOptionLevel optionLevel, SocketOptionName optionName, Int32 optionValue)
		{
			#if island
			try { fIslandSocket.SetSocketOption((RemObjects.Elements.System.SocketOptionLevel)optionLevel, (RemObjects.Elements.System.SocketOptionName)optionName, optionValue); }
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			#if cooper
			InternalSetSocketOption(optionLevel, optionName, optionValue);
			#else
			void *lValue = &optionValue;
			InternalSetSocketOption(optionLevel, optionName, lValue, sizeof(Int32));
			#endif
			#endif
		}

		public void SetSocketOption(SocketOptionLevel optionLevel, SocketOptionName optionName, Boolean optionValue)
		{
			#if island
			try { fIslandSocket.SetSocketOption((RemObjects.Elements.System.SocketOptionLevel)optionLevel, (RemObjects.Elements.System.SocketOptionName)optionName, optionValue); }
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			#if cooper
			InternalSetSocketOption(optionLevel, optionName, (Int32)optionValue);
			#else
			void *lValue = &optionValue;
			InternalSetSocketOption(optionLevel, optionName, lValue, sizeof(Boolean));
			#endif
			#endif
		}

		public void SetSocketOption(SocketOptionLevel optionLevel, SocketOptionName optionName, Object optionValue)
		{
			#if island
			var linger = optionValue as LingerOption;
			if (linger == null)
				throw new Exception("Object socket options require a LingerOption");
			try { fIslandSocket.SetSocketOption((RemObjects.Elements.System.SocketOptionLevel)optionLevel, (RemObjects.Elements.System.SocketOptionName)optionName, new RemObjects.Elements.System.LingerOption(linger.Enabled, linger.LingerTime)); }
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			#if cooper
			if (optionName == SocketOptionName.Linger  && optionName == SocketOptionName.DontLinger)
			{
				var lValue = (LingerOption)optionValue;
				fHandle.setSoLinger(lValue.Enabled, lValue.LingerTime);
			}
			#else
			void *lValue = &optionValue;
			InternalSetSocketOption(optionLevel, optionName, lValue, sizeof(Object));
			#endif
			#endif
		}

		public void SetSocketOption(SocketOptionLevel optionLevel, SocketOptionName optionName, Byte[] optionValue)
		{
			#if island
			try { fIslandSocket.SetSocketOption((RemObjects.Elements.System.SocketOptionLevel)optionLevel, (RemObjects.Elements.System.SocketOptionName)optionName, optionValue); }
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			#if cooper
			InternalSetSocketOption(optionLevel, optionName, optionValue[0]);
			#else
			void *lValue = &optionValue[0];
			InternalSetSocketOption(optionLevel, optionName, lValue, length(optionValue));
			#endif
			#endif
		}

		private new void Dispose()
		{
			#if island
			fIsClosing = 1;
			try { fIslandSocket.Close(); }
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			finally { Connected = false; }
			#else
			fIsClosing = 1;

			#if cooper
			if (!fIsServer)
				fHandle.close();
			else
				fServerHandle.close();
			#else
			#if posix || toffee || darwin
			if (rtl.close(fHandle) != 0)
				;//throw new Exception("Error closing socket");
			#else
			if (rtl.closesocket(fHandle) != 0)
				;//throw new Exception("Error closing socket");
			#endif
			#endif

			Connected = false;
			#endif
		}

		public void Close()
		{
			Dispose();
		}

		public void Shutdown(SocketShutdown how)
		{
			#if island
			try
			{
				fIslandSocket.Shutdown((RemObjects.Elements.System.SocketShutdown)how);
			}
			catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
			#if cooper
			if (fIsServer)
				fServerHandle.close();
			else
				fHandle.close();
			#else
			if (rtl.shutdown(fHandle, (int)how) != 0)
				throw new Exception("Error closing socket");
			#endif
			#endif
		}

		public Int32 Available
		{
			get
			{
			#if island
				try { return fIslandSocket.DataAvailable(); }
				catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			#else
				#if cooper
				if (fSocketInput != null)
					return fSocketInput.available();
				else
					return 0;
				#else
				rtl.u_long lData = 0;
				var lError = false;
				#if posix || toffee || darwin
				lError = rtl.ioctl(fHandle, FIONREAD, &lData) < 0;
				#else
				var lRes = 0;
				if (rtl.ioctlsocket(fHandle, rtl.FIONREAD, &lData) != 0)
				{
					lRes = rtl.WSAGetLastError();
				}
				lError = (lRes != 0) && (lRes != rtl.WSAEOPNOTSUPP);
				#endif
				if (lError)
					lData = 0;
					//throw new Exception("Error calling ioctl function");

				return lData;
				#endif
				#endif
			}
		}

		#if island
		public EndPoint LocalEndPoint
		{
			get
			{
				try { return fLocalEndPointOverride ?? FromIslandEndPoint(fIslandSocket.LocalEndPoint); }
				catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			}
			set { fLocalEndPointOverride = value; }
		}
		#else
		public EndPoint LocalEndPoint { get; set; }
		#endif
		public SocketType SocketType { get; set; }
		public AddressFamily AddressFamily { get; set; }
		public ProtocolType ProtocolType { get; set; }
		#if island
		public EndPoint RemoteEndPoint
		{
			get
			{
				try { return fRemoteEndPointOverride ?? FromIslandEndPoint(fIslandSocket.RemoteEndPoint); }
				catch (RemObjects.Elements.System.SocketException e) { throw new SocketException(e); }
			}
			set { fRemoteEndPointOverride = value; }
		}
		#else
		public EndPoint RemoteEndPoint { get; set; }
		#endif
	}


	// Generated from /Users/mh/Xcode/DerivedData/Fire-beiaefoboptwvtbxtvecylpnprxy/Build/Products/Debug/Fire.app/Contents/Resources/Mono/lib/mono/2.0/System.dll
	public class SocketException : Exception
	{
		public SocketException()
		{
		}

		public SocketException(Int32 error) : base("Socket operation failed (native error " + error.ToString() + ")")
		{
			this.ErrorCode = error;
		}

		#if island
		internal SocketException(RemObjects.Elements.System.SocketException error) : base(error.Message)
		{
			ErrorCode = error.ErrorCode;
		}
		#endif

		public SocketException(String message) : base(message)
		{
		}

		public SocketException(String message, Exception innerException) : base(message, innerException)
		{
		}

		public Int32 ErrorCode { get; set; }
		//public SocketError SocketErrorCode { get; set; }
		//public override String Message { get; set; }
	}

	#endif

	public class SocketAcceptInterruptedException : Exception
	{
		public SocketAcceptInterruptedException()
			: base("Socket accept was interrupted because the listening socket was closed.")
		{
		}
	}
}
