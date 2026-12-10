/*---------------------------------------------------------------------------
  RemObjects Internet Pack for .NET
  (c)opyright RemObjects Software, LLC. 2003-2016. All rights reserved.
---------------------------------------------------------------------------*/
#if toffee || cooper
using RemObjects.Elements.RTL.Reflection;
#endif

namespace RemObjects.InternetPack.Http
{
#if DESIGN
	[System.Drawing.ToolboxBitmap(typeof(Server), "Glyphs.HttpServer.bmp")]
#endif
	public class HttpServer : Server
	{
		internal const String DEFAULT_SERVER_NAME = "InternetPack HTTP Server";

		public HttpServer()
		{
			this.DefaultPort = 80;
			this.MaxRequestBodyBytes = 16 * 1024 * 1024;
			this.KeepAlive = true;
			this.ServerName = DEFAULT_SERVER_NAME;
			this.ValidateRequests = true;
		}

#if FULLFRAMEWORK
		public HttpServer(IContainer container)
			: this()
		{
			container.Add(this);
		}
#endif

		public override Type GetWorkerClass()
		{
			return typeof(HttpWorker);
		}

		#region Properties
		/// Maximum decoded request body in bytes. Zero permits empty bodies only.
		public Int32 MaxRequestBodyBytes
		{
			get { return fMaxRequestBodyBytes; }
			set
			{
				if (value < 0) throw new ArgumentOutOfRangeException("MaxRequestBodyBytes");
				fMaxRequestBodyBytes = value;
			}
		}
		private Int32 fMaxRequestBodyBytes;

		[Category("Server")]
		[DefaultValue(true)]
		public Boolean KeepAlive { get; set; }

		[Category("Server")]
		[DefaultValue(true)]
		public Boolean ValidateRequests { get; set; }

		[Category("Server")]
		[DefaultValue(DEFAULT_SERVER_NAME)]
		public String ServerName { get; set; }
		#endregion

		#region Events
		public event HttpRequestEventHandler HttpRequest;

		protected virtual void TriggerHttpRequest(HttpRequestEventArgs e)
		{
			if (this.HttpRequest != null)
			{
				this.HttpRequest(this, e);
			}
		}
		#endregion

		#region Methods for implementation in descendand classes
		protected virtual void HandleHttpRequest(Connection connection, HttpServerRequest request, HttpServerResponse response)
		{
			this.TriggerHttpRequest(new HttpRequestEventArgs(connection, request, response));
		}
		#endregion

		// Internal worker class
		sealed class HttpWorker : Worker
		{
			private new HttpServer Owner
			{
				get
				{
					return (HttpServer)base.Owner;
				}
			}

			protected override void DoWork()
			{
				try
				{
					ProcessRequests();
				}
				catch (SocketException ex)
				{
					/* 10054 means the connection was closed by the client while reading from the socket.
					 * we'll just terminate the thread gracefully, as if this was expected. */
					if (ex.ErrorCode != 10054)
						throw;
				}
			}

			private void ProcessRequests()
			{
				do
				{
					ProcessRequest();
				}
				while (this.DataConnection.Connected);

				this.DataConnection.Close();
			}

#if ECHOES
			[System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.NoInlining)]
#endif
			private void ProcessRequest()
			{
				// Return before waiting for the next request so the worker does not retain
				// the completed request and its body on an idle keep-alive connection.
				HttpServerResponse lResponse = null;

				try
				{
					HttpHeaders lHeaders = HttpHeaders.CreateRequest(DataConnection);
					if (lHeaders == null)
					{
						DataConnection.Close(); // disconnected
						return;
					}
					HttpServerRequest lRequest = new HttpServerRequest(DataConnection, lHeaders);

					if (Owner.ValidateRequests)
						lRequest.Validate();

					lRequest.PrepareContent(Owner.MaxRequestBodyBytes);

					lResponse = new HttpServerResponse();
					lResponse.KeepAlive = (lRequest.KeepAlive && Owner.KeepAlive);
					lResponse.Header.SetHeaderValue("Server", Owner.ServerName);
					lResponse.StreamingConnection = DataConnection;

					this.Owner.HandleHttpRequest(DataConnection, lRequest, lResponse);

					lRequest.FlushContent();

					if (!lResponse.HandledManually)
						lResponse.WriteToConnection(DataConnection);

					if (lResponse.HandledManually && !lResponse.ManualResponseCompleted)
						this.DataConnection.Close();
					else if (!lRequest.KeepAlive || !this.Owner.KeepAlive)
						this.DataConnection.Close();
				}
				catch (HttpRequestInvalidException e)
				{
					if (lResponse != null && lResponse.HandledManually)
						this.DataConnection.Close();
					else
						this.SendError(e.ErrorCode, e);
				}
				catch (ConnectionClosedException)
				{
					this.DataConnection.Close();
				}
				catch (SocketException)
				{
					this.DataConnection.Close();
				}
				catch (Exception e)
				{
					if (lResponse != null && lResponse.HandledManually)
						this.DataConnection.Close();
					else
						this.SendError(HttpStatusCode.InternalServerError, e);
				}
			}

			private void SendError(HttpStatusCode code, Exception ex)
			{
				HttpServerResponse lResponse = new HttpServerResponse();
				lResponse.Header.SetHeaderValue("Server", this.Owner.ServerName);
				lResponse.SendError(code, ex);
				lResponse.WriteToConnection(this.DataConnection);

				this.DataConnection.Close();
			}
		}
	}
}
