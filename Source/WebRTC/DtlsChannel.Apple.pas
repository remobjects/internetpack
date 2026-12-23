namespace RemObjects.InternetPack.WebRTC;

uses Foundation, Security, CoreFoundation, Network, RemObjects.Elements.RTL;

type
  DtlsRecord = assembly class
  public
    property Payload: array of Byte;
  end;
  // Network.framework owns the DTLS record engine. WebRTC authenticates the
  // certificate's exact DER fingerprint from the signed remote description.
  DtlsChannel = public class
  private
    fQueue := dispatch_queue_create('com.remobjects.internetpack.dtls',nil);
    fParameters: nw_parameters_t;
    fListener: nw_listener_t;
    fConnection: nw_connection_t;
    fInput := new RemObjects.Elements.RTL.List<DtlsRecord>;
    fGuard := new NSObject;
    fReady,fClosed,fStream: Boolean;
    fAdapter: IceDatagramSocket;
    fEnginePort: UInt16;
    fClient: Boolean;
    fFailed: String;
    fPendingWrites: Integer;
    fHeader := new Byte[4];
    fChunk, fMessage: array of Byte;
    fOffset, fUsed: Integer;
    fReadPaused: Boolean;

    class method Matches(aTrust: sec_trust_t; aFingerprint: String): Boolean;
    begin
      result := false;
      var trust := sec_trust_copy_ref(aTrust);
      if trust = nil then exit;
      try
        var cert := SecTrustGetCertificateAtIndex(trust,0);
        if cert = nil then exit;
        var der := SecCertificateCopyData(cert);
        if der = nil then exit;
        try
          var digest := new Byte[32];
          CC_SHA256(CFDataGetBytePtr(der),UInt32(CFDataGetLength(der)),@digest[0]);
          result := RemObjects.Elements.RTL.Convert.ToHexString(digest).ToUpperInvariant = aFingerprint;
        finally CFRelease(der); end;
      finally CFRelease(trust); end;
    end;

    method Fail(aError: String);
    begin
      locking fGuard do begin fReady := false; fFailed := aError; end;
    end;

    method ArmRead(aConnection: nw_connection_t);
    begin
      var lRead: nw_connection_receive_completion_t := (data,context,complete,error) -> begin
        if assigned(error) then begin Fail('DTLS receive failed.'); exit; end;
        if assigned(data) then begin
          var ptr: ^Void;
          var size: NativeUInt;
          var lMapping := dispatch_data_create_map(data,@ptr,@size);
          if (not assigned(lMapping)) or (size > 16384) then begin Fail('Invalid DTLS record size.'); exit; end;
          if size > 0 then begin
            var bytes := new Byte[size];
            rtl.memcpy(@bytes[0],ptr,size);
            // Retain the mapping until the bytes are copied.
            dispatch_data_get_size(lMapping);
            locking fGuard do begin
              if fClosed then exit;
              if fInput.Count >= 64 then begin fFailed := 'DTLS receive queue is full.'; exit; end;
              var recordItem := new DtlsRecord;
              recordItem.Payload := bytes;
              fInput.Add(recordItem);
            end;
          end;
        end;
        locking fGuard do if fClosed then exit;
        locking fGuard do begin
          if fStream and not complete and (fInput.Count >= 32) then begin
            fReadPaused := true;
            exit;
          end;
        end;
        if fStream and complete then
          Fail('TLS stream closed.')
        else
          ArmRead(aConnection);
      end;
      if fStream then
        nw_connection_receive(aConnection,1,16384,lRead)
      else
        nw_connection_receive_message(aConnection,lRead);
    end;

    method Attach(aConnection: nw_connection_t);
    begin
      locking fGuard do begin
        if fClosed or assigned(fConnection) then begin nw_connection_cancel(aConnection); exit; end;
        fConnection := aConnection;
      end;
      nw_connection_set_queue(aConnection,fQueue);
      nw_connection_set_state_changed_handler(aConnection,(state,error) -> begin
        if state = nw_connection_state_t.nw_connection_state_ready then begin
          locking fGuard do fReady := not fClosed;
          ArmRead(aConnection);
        end
        else if state = nw_connection_state_t.nw_connection_state_failed then
          Fail('DTLS handshake or peer authentication failed.');
      end);
      nw_connection_start(aConnection);
    end;

  public
    constructor(aIdentity: DtlsIdentity; aFingerprint: String; aStream: Boolean := false);
    begin
      if length(aFingerprint) <> 64 then raise new Exception('Expected a SHA-256 DTLS fingerprint.');
      var fingerprint := aFingerprint.ToUpperInvariant;
      var localIdentity := sec_identity_create(aIdentity.Identity);
      if not assigned(localIdentity) then raise new Exception('Could not create DTLS identity.');
      fStream := aStream;
      var lConfigure: nw_parameters_configure_protocol_block_t := options -> begin
        var sec := nw_tls_copy_sec_protocol_options(options);
        if aStream then begin
          sec_protocol_options_set_min_tls_protocol_version(sec,tls_protocol_version_t.tls_protocol_version_TLSv12);
          sec_protocol_options_set_tls_resumption_enabled(sec,false);
        end
        else begin
          sec_protocol_options_set_min_tls_protocol_version(sec,tls_protocol_version_t.tls_protocol_version_DTLSv12);
          sec_protocol_options_set_max_tls_protocol_version(sec,tls_protocol_version_t.tls_protocol_version_DTLSv12);
        end;
        sec_protocol_options_set_local_identity(sec,localIdentity);
        sec_protocol_options_set_peer_authentication_required(sec,true);
        sec_protocol_options_set_verify_block(sec,(metadata,trust,done) -> begin
          var matchesPin := Matches(trust,fingerprint);          if not matchesPin then Fail('The DTLS certificate does not match the paired peer.');          done(matchesPin);
        end,fQueue);
      end;
      if aStream then
        fParameters := nw_parameters_create_secure_tcp(lConfigure,options -> nw_tcp_options_set_no_delay(options,true))
      else
        fParameters := nw_parameters_create_secure_udp(lConfigure,options -> begin end);
      if not assigned(fParameters) then raise new Exception('Could not configure secure transport.');
    end;

    // Apple's DTLS engine takes a UDP endpoint. An app framer inserted
    // beneath it changes the record type to stream TLS. A loopback socket
    // carries only encrypted datagrams between the engine and the ICE socket.
    method StartRecords(aClient: Boolean);
    begin
      fClient := aClient;
      fAdapter := new IceDatagramSocket('127.0.0.1');
      if aClient then begin
        var reservation := new IceDatagramSocket('127.0.0.1');
        fEnginePort := reservation.Port;
        reservation.Close;
        Bind('127.0.0.1',RemObjects.Elements.RTL.Convert.ToString(Int32(fEnginePort)));
        Connect('127.0.0.1',RemObjects.Elements.RTL.Convert.ToString(Int32(fAdapter.Port)));
      end
      else Listen('127.0.0.1','0');
    end;

    method RecordsReady: Boolean;
    begin
      if not fClient then fEnginePort := Port;
      result := fEnginePort <> 0;
    end;

    method FeedRecord(a: array of Byte);
    begin
      if RecordsReady then fAdapter.Send(a,'127.0.0.1',fEnginePort);
    end;

    method TakeRecord: nullable array of Byte;
    begin
      var host: String;
      var port: UInt16;
      result := fAdapter.Receive(out host,out port);
      if not assigned(result) then exit;
      if (host <> '127.0.0.1') or (port <> fEnginePort) then exit nil;
      if (length(result) < 13) or (result[1] <> $fe) then
        raise new Exception('The DTLS provider emitted an incompatible record.');
    end;

    method Bind(aHost,aPort: String);
    begin
      nw_parameters_set_local_endpoint(fParameters,nw_endpoint_create_host(NSString(aHost).UTF8String,NSString(aPort).UTF8String));
    end;

    method Listen(aHost,aPort: String);
    begin
      nw_parameters_set_local_endpoint(fParameters,nw_endpoint_create_host(NSString(aHost).UTF8String,NSString(aPort).UTF8String));
      fListener := nw_listener_create(fParameters);
      if not assigned(fListener) then raise new Exception('Could not create DTLS listener.');
      nw_listener_set_queue(fListener,fQueue);
      nw_listener_set_state_changed_handler(fListener,(state,error) -> begin
        if state = nw_listener_state_t.nw_listener_state_failed then Fail('DTLS listener failed.');
      end);
      nw_listener_set_new_connection_handler(fListener,c -> Attach(c));
      nw_listener_start(fListener);
    end;

    method Port: UInt16;
    begin
      if not assigned(fListener) then exit 0;
      result := nw_listener_get_port(fListener);
    end;

    method Connect(aHost,aPort: String);
    begin
      var endpoint := nw_endpoint_create_host(NSString(aHost).UTF8String,NSString(aPort).UTF8String);
      var connection := nw_connection_create(endpoint,fParameters);
      if not assigned(connection) then raise new Exception('Could not create DTLS connection.');
      Attach(connection);
    end;

    method Established: Boolean;
    begin
      locking fGuard do begin
        if assigned(fFailed) then raise new Exception(fFailed);
        result := fReady;
      end;
    end;

    method Send(aPlaintext: array of Byte);
    begin
      if not Established or (length(aPlaintext) = 0) then raise new Exception('DTLS channel is not ready.');
      var data := dispatch_data_create(@aPlaintext[0],length(aPlaintext),nil,nil);
      nw_connection_send(fConnection,data,NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT,true,error -> begin
        if assigned(error) then Fail('DTLS send failed.');
      end);
    end;

    method Receive: nullable array of Byte;
    begin
      locking fGuard do begin
        if assigned(fFailed) and (fInput.Count = 0) then raise new Exception(fFailed);
        if fInput.Count = 0 then exit nil;
        result := fInput[0].Payload;
        fInput.RemoveAt(0);
        if fReadPaused and (fInput.Count < 16) then begin
          fReadPaused := false;
          ArmRead(fConnection);
        end;
      end;
    end;

    // One serialized reader and writer per stream. TCP can split or
    // coalesce frames independently of the sender's write boundaries.
    method ReceiveFrame: nullable array of Byte;
    begin
      if not fStream then
        raise new Exception('Expected a TLS stream.');
      loop begin
        if not assigned(fChunk) then begin
          fChunk := Receive;
          if not assigned(fChunk) then
            exit nil;
          fOffset := 0;
        end;
        var lBuffer := coalesce(fMessage,fHeader);
        var lCount := length(lBuffer)-fUsed;
        if lCount > length(fChunk)-fOffset then
          lCount := length(fChunk)-fOffset;
        rtl.memcpy(@lBuffer[fUsed],@fChunk[fOffset],lCount);
        inc(fOffset,lCount);
        inc(fUsed,lCount);
        if fOffset = length(fChunk) then
          fChunk := nil;
        if fUsed = length(lBuffer) then begin
          fUsed := 0;
          if assigned(fMessage) then begin
            fMessage := nil;
            exit lBuffer;
          end;
          var lSize := SctpPacket.Read32(fHeader,0);
          if (lSize = 0) or (lSize > 65536) then begin
            Close;
            raise new Exception('Invalid TLS frame length.');
          end;
          fMessage := new Byte[lSize];
        end;
      end;
    end;

    method TrySendFrame([Ownership(OwnershipKind.Shared)] aMessage: array of Byte): Boolean;
    begin
      if not fStream or (length(aMessage) = 0) or (length(aMessage) > 65536) then
        raise new Exception('Invalid TLS frame.');
      locking fGuard do begin
        if assigned(fFailed) then
          raise new Exception(fFailed);
        if not fReady or (fPendingWrites >= 4) then
          exit false;
        var lFrame := new Byte[length(aMessage)+4];
        SctpPacket.Write32(lFrame,0,UInt32(length(aMessage)));
        rtl.memcpy(@lFrame[4],@aMessage[0],length(aMessage));
        var lData := dispatch_data_create(@lFrame[0],length(lFrame),nil,nil);
        inc(fPendingWrites);
        nw_connection_send(fConnection,lData,NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT,true,error -> begin
          locking fGuard do dec(fPendingWrites);
          if assigned(error) then
            Fail('TLS send failed.');
        end);
        result := true;
      end;
    end;

    method Close;
    begin
      locking fGuard do begin
        fClosed := true;
        fReady := false;
        fInput.RemoveAll;
        fAdapter:Close;
        if assigned(fConnection) then nw_connection_cancel(fConnection);
        if assigned(fListener) then nw_listener_cancel(fListener);
        fConnection := nil;
        fListener := nil;
        fParameters := nil;
      end;
    end;
  end;
end.
