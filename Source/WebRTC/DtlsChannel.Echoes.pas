namespace RemObjects.InternetPack.WebRTC;

uses System, RemObjects.Elements.RTL, System.Runtime.InteropServices;

type
  Handle = System.IntPtr;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  VerifyLeaf = public delegate(aStore,aArgument: System.IntPtr): Int32;

  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  EVP_PKEY_CTX_new_from_name_t = delegate(aLib: Handle; name: String; props: Handle): Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  EVP_PKEY_keygen_init_t = delegate(ctx: Handle): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  EVP_PKEY_CTX_set_group_name_t = delegate(ctx: Handle; groupName: String): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  EVP_PKEY_generate_t = delegate(ctx: Handle; out key: Handle): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  EVP_PKEY_CTX_free_t = delegate(ctx: Handle);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  EVP_PKEY_free_t = delegate(key: Handle);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_new_t = delegate: Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_set_version_t = delegate(cert: Handle; version: IntPtr): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_get_serialNumber_t = delegate(cert: Handle): Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  ASN1_INTEGER_set_t = delegate(value: Handle; number: IntPtr): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_getm_notBefore_t = delegate(cert: Handle): Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_getm_notAfter_t = delegate(cert: Handle): Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_gmtime_adj_t = delegate(value: Handle; offset: IntPtr): Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_set_pubkey_t = delegate(cert,key: Handle): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_get_subject_name_t = delegate(cert: Handle): Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_NAME_add_entry_by_txt_t = delegate(name: Handle; field: String; kind: Int32; value: String; size,position,mode: Int32): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_set_issuer_name_t = delegate(cert,name: Handle): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  EVP_sha256_t = delegate: Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_sign_t = delegate(cert,key,digest: Handle): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_digest_t = delegate(cert,digest: Handle; [OutAttribute] buffer: array of Byte; out size: UInt32): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_free_t = delegate(cert: Handle);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  X509_STORE_CTX_get0_cert_t = delegate(store: Handle): Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  BIO_s_dgram_mem_t = delegate: Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  BIO_new_t = delegate(kind: Handle): Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  BIO_read_t = delegate(bio: Handle; [OutAttribute] buffer: array of Byte; size: Int32): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  BIO_write_t = delegate(bio: Handle; buffer: array of Byte; size: Int32): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  BIO_free_t = delegate(bio: Handle): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  DTLS_method_t = delegate: Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_CTX_new_t = delegate(kind: Handle): Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_CTX_free_t = delegate(ctx: Handle);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_CTX_use_certificate_t = delegate(ctx,cert: Handle): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_CTX_use_PrivateKey_t = delegate(ctx,key: Handle): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_CTX_set_verify_t = delegate(ctx: Handle; mode: Int32; callback: Handle);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_CTX_set_cert_verify_callback_t = delegate(ctx,callback,argument: Handle);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_new_t = delegate(ctx: Handle): Handle;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_free_t = delegate(connection: Handle);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_set_bio_t = delegate(connection,input,output: Handle);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_set_connect_state_t = delegate(connection: Handle);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_set_accept_state_t = delegate(connection: Handle);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_ctrl_t = delegate(connection: Handle; command: Int32; value,pointer: Handle): IntPtr;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_set_options_t = delegate(connection: Handle; options: UInt64): UInt64;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_do_handshake_t = delegate(connection: Handle): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_get_error_t = delegate(connection: Handle; status: Int32): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_read_t = delegate(connection: Handle; [OutAttribute] buffer: array of Byte; size: Int32): Int32;
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
  SSL_write_t = delegate(connection: Handle; buffer: array of Byte; size: Int32): Int32;

  // Resolve versioned host libraries explicitly. On macOS unversioned
  // libcrypto may resolve to the incompatible system compatibility stub.
  DtlsProvider = assembly static class
  private
    class var fLoader := typeOf(System.Object).Assembly.GetType('System.Runtime.InteropServices.NativeLibrary',true);
    class var fCrypto := Load('crypto');
    class var fSsl := Load('ssl');

    class method Load(name: String): Handle;
    begin
      var candidates: array of String;
      if RuntimeInformation.IsOSPlatform(OSPlatform.OSX) then
        candidates := ['/opt/homebrew/opt/openssl@3/lib/lib'+name+'.3.dylib','/usr/local/opt/openssl@3/lib/lib'+name+'.3.dylib','lib'+name+'.3.dylib']
      else if RuntimeInformation.IsOSPlatform(OSPlatform.Windows) then
        case RuntimeInformation.ProcessArchitecture of
          Architecture.X64: candidates := ['lib'+name+'-3-x64.dll','lib'+name+'-3.dll'];
          Architecture.Arm64: candidates := ['lib'+name+'-3-arm64.dll','lib'+name+'-3.dll'];
          else candidates := ['lib'+name+'-3.dll'];
        end
      else candidates := ['lib'+name+'.so.3'];
      var loader := fLoader.GetMethod('Load',[typeOf(String)]);
      for each candidate in candidates do try
        exit Handle(loader.Invoke(nil,[candidate]));
      except
        on e: System.Reflection.TargetInvocationException do
          if not (e.InnerException is DllNotFoundException) then raise;
      end;
      raise new DllNotFoundException('InternetPack DTLS requires host OpenSSL 3.2 or later (lib'+name+').');
    end;

    class method Symbol(aModule: Handle; name: String): Handle;
    begin
      result := Handle(fLoader.GetMethod('GetExport').Invoke(nil,[aModule,name]));
    end;
  public
    class var EVP_PKEY_CTX_new_from_name := EVP_PKEY_CTX_new_from_name_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'EVP_PKEY_CTX_new_from_name'),typeOf(EVP_PKEY_CTX_new_from_name_t)));
    class var EVP_PKEY_keygen_init := EVP_PKEY_keygen_init_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'EVP_PKEY_keygen_init'),typeOf(EVP_PKEY_keygen_init_t)));
    class var EVP_PKEY_CTX_set_group_name := EVP_PKEY_CTX_set_group_name_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'EVP_PKEY_CTX_set_group_name'),typeOf(EVP_PKEY_CTX_set_group_name_t)));
    class var EVP_PKEY_generate := EVP_PKEY_generate_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'EVP_PKEY_generate'),typeOf(EVP_PKEY_generate_t)));
    class var EVP_PKEY_CTX_free := EVP_PKEY_CTX_free_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'EVP_PKEY_CTX_free'),typeOf(EVP_PKEY_CTX_free_t)));
    class var EVP_PKEY_free := EVP_PKEY_free_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'EVP_PKEY_free'),typeOf(EVP_PKEY_free_t)));
    class var X509_new := X509_new_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_new'),typeOf(X509_new_t)));
    class var X509_set_version := X509_set_version_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_set_version'),typeOf(X509_set_version_t)));
    class var X509_get_serialNumber := X509_get_serialNumber_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_get_serialNumber'),typeOf(X509_get_serialNumber_t)));
    class var ASN1_INTEGER_set := ASN1_INTEGER_set_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'ASN1_INTEGER_set'),typeOf(ASN1_INTEGER_set_t)));
    class var X509_getm_notBefore := X509_getm_notBefore_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_getm_notBefore'),typeOf(X509_getm_notBefore_t)));
    class var X509_getm_notAfter := X509_getm_notAfter_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_getm_notAfter'),typeOf(X509_getm_notAfter_t)));
    class var X509_gmtime_adj := X509_gmtime_adj_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_gmtime_adj'),typeOf(X509_gmtime_adj_t)));
    class var X509_set_pubkey := X509_set_pubkey_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_set_pubkey'),typeOf(X509_set_pubkey_t)));
    class var X509_get_subject_name := X509_get_subject_name_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_get_subject_name'),typeOf(X509_get_subject_name_t)));
    class var X509_NAME_add_entry_by_txt := X509_NAME_add_entry_by_txt_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_NAME_add_entry_by_txt'),typeOf(X509_NAME_add_entry_by_txt_t)));
    class var X509_set_issuer_name := X509_set_issuer_name_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_set_issuer_name'),typeOf(X509_set_issuer_name_t)));
    class var EVP_sha256 := EVP_sha256_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'EVP_sha256'),typeOf(EVP_sha256_t)));
    class var X509_sign := X509_sign_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_sign'),typeOf(X509_sign_t)));
    class var X509_digest := X509_digest_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_digest'),typeOf(X509_digest_t)));
    class var X509_free := X509_free_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_free'),typeOf(X509_free_t)));
    class var X509_STORE_CTX_get0_cert := X509_STORE_CTX_get0_cert_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'X509_STORE_CTX_get0_cert'),typeOf(X509_STORE_CTX_get0_cert_t)));
    class var BIO_s_dgram_mem := BIO_s_dgram_mem_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'BIO_s_dgram_mem'),typeOf(BIO_s_dgram_mem_t)));
    class var BIO_new := BIO_new_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'BIO_new'),typeOf(BIO_new_t)));
    class var BIO_read := BIO_read_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'BIO_read'),typeOf(BIO_read_t)));
    class var BIO_write := BIO_write_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'BIO_write'),typeOf(BIO_write_t)));
    class var BIO_free := BIO_free_t(Marshal.GetDelegateForFunctionPointer(Symbol(fcrypto,'BIO_free'),typeOf(BIO_free_t)));
    class var DTLS_method := DTLS_method_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'DTLS_method'),typeOf(DTLS_method_t)));
    class var SSL_CTX_new := SSL_CTX_new_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_CTX_new'),typeOf(SSL_CTX_new_t)));
    class var SSL_CTX_free := SSL_CTX_free_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_CTX_free'),typeOf(SSL_CTX_free_t)));
    class var SSL_CTX_use_certificate := SSL_CTX_use_certificate_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_CTX_use_certificate'),typeOf(SSL_CTX_use_certificate_t)));
    class var SSL_CTX_use_PrivateKey := SSL_CTX_use_PrivateKey_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_CTX_use_PrivateKey'),typeOf(SSL_CTX_use_PrivateKey_t)));
    class var SSL_CTX_set_verify := SSL_CTX_set_verify_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_CTX_set_verify'),typeOf(SSL_CTX_set_verify_t)));
    class var SSL_CTX_set_cert_verify_callback := SSL_CTX_set_cert_verify_callback_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_CTX_set_cert_verify_callback'),typeOf(SSL_CTX_set_cert_verify_callback_t)));
    class var SSL_new := SSL_new_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_new'),typeOf(SSL_new_t)));
    class var SSL_free := SSL_free_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_free'),typeOf(SSL_free_t)));
    class var SSL_set_bio := SSL_set_bio_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_set_bio'),typeOf(SSL_set_bio_t)));
    class var SSL_set_connect_state := SSL_set_connect_state_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_set_connect_state'),typeOf(SSL_set_connect_state_t)));
    class var SSL_set_accept_state := SSL_set_accept_state_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_set_accept_state'),typeOf(SSL_set_accept_state_t)));
    class var SSL_ctrl := SSL_ctrl_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_ctrl'),typeOf(SSL_ctrl_t)));
    class var SSL_set_options := SSL_set_options_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_set_options'),typeOf(SSL_set_options_t)));
    class var SSL_do_handshake := SSL_do_handshake_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_do_handshake'),typeOf(SSL_do_handshake_t)));
    class var SSL_get_error := SSL_get_error_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_get_error'),typeOf(SSL_get_error_t)));
    class var SSL_read := SSL_read_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_read'),typeOf(SSL_read_t)));
    class var SSL_write := SSL_write_t(Marshal.GetDelegateForFunctionPointer(Symbol(fssl,'SSL_write'),typeOf(SSL_write_t)));
  end;

  DtlsIdentity = public class
  private
    fKey,fCert: Handle;
  assembly
    property Certificate: Handle read fCert;
    property Key: Handle read fKey;
    class method Digest(cert: Handle): String;
    begin
      var data := new Byte[32];
      var count: UInt32;
      if (cert = Handle.Zero) or (DtlsProvider.X509_digest(cert,DtlsProvider.EVP_sha256(),data,out count) <> 1) or (count <> 32) then
        raise new System.Exception('Could not fingerprint DTLS certificate.');
      result := RemObjects.Elements.RTL.Convert.ToHexString(data).ToUpperInvariant;
    end;
  public
    property Fingerprint: String; readonly;
    constructor;
    begin
      var ctx := DtlsProvider.EVP_PKEY_CTX_new_from_name(Handle.Zero,'EC',Handle.Zero);
      if ctx = Handle.Zero then raise new System.Exception('OpenSSL EC provider unavailable.');
      try
        if (DtlsProvider.EVP_PKEY_keygen_init(ctx) <= 0) or (DtlsProvider.EVP_PKEY_CTX_set_group_name(ctx,'prime256v1') <= 0) or
           (DtlsProvider.EVP_PKEY_generate(ctx,out fKey) <= 0) then raise new System.Exception('Could not create ephemeral DTLS identity.');
        fCert := DtlsProvider.X509_new();
        if fCert = Handle.Zero then raise new System.Exception('Could not allocate DTLS certificate.');
        var name := DtlsProvider.X509_get_subject_name(fCert);
        if (DtlsProvider.X509_set_version(fCert,new IntPtr(2)) <> 1) or
           (DtlsProvider.ASN1_INTEGER_set(DtlsProvider.X509_get_serialNumber(fCert),new IntPtr(1)) <> 1) or
           (DtlsProvider.X509_gmtime_adj(DtlsProvider.X509_getm_notBefore(fCert),new IntPtr(-60)) = Handle.Zero) or
           (DtlsProvider.X509_gmtime_adj(DtlsProvider.X509_getm_notAfter(fCert),new IntPtr(86400)) = Handle.Zero) or
           (DtlsProvider.X509_NAME_add_entry_by_txt(name,'CN',$1001,'InternetPack',-1,-1,0) <> 1) or
           (DtlsProvider.X509_set_issuer_name(fCert,name) <> 1) or (DtlsProvider.X509_set_pubkey(fCert,fKey) <> 1) or
           (DtlsProvider.X509_sign(fCert,fKey,DtlsProvider.EVP_sha256()) <= 0) then raise new System.Exception('Could not sign DTLS certificate.');
        Fingerprint := Digest(fCert);
      except
        Close;
        raise;
      finally
        DtlsProvider.EVP_PKEY_CTX_free(ctx);
      end;
    end;
    method Close;
    begin
      DtlsProvider.X509_free(fCert);
      fCert := Handle.Zero;
      DtlsProvider.EVP_PKEY_free(fKey);
      fKey := Handle.Zero;
    end;
  end;

  DtlsChannel = public class
  private
    fContext,fSSL,fInput,fOutput: Handle;
    fVerify: VerifyLeaf;
    fReady: Boolean;
    fExpected: String;
    fBuffer := new Byte[65535];

    method Verify(aStore,aArgument: Handle): Int32;
    begin
      try
        result := if DtlsIdentity.Digest(DtlsProvider.X509_STORE_CTX_get0_cert(aStore)) = fExpected then 1 else 0;
      except
        result := 0;
      end;
    end;

    method Check(status: Int32);
    begin
      if status > 0 then exit;
      var error := DtlsProvider.SSL_get_error(fSSL,status);
      if not (error in [2,3]) then raise new System.Exception('DTLS handshake or record verification failed ('+error.ToString+').');
    end;

    method CopyBuffer(count: Int32): nullable array of Byte;
    begin
      if count <= 0 then exit nil;
      result := new Byte[count];
      System.Array.Copy(fBuffer,result,count);
    end;

  public
    constructor(aIdentity: DtlsIdentity; aFingerprint: String);
    begin
      fExpected := aFingerprint;
      fContext := DtlsProvider.SSL_CTX_new(DtlsProvider.DTLS_method());
      try
        if (fContext = Handle.Zero) or (DtlsProvider.SSL_CTX_use_certificate(fContext,aIdentity.Certificate) <> 1) or
           (DtlsProvider.SSL_CTX_use_PrivateKey(fContext,aIdentity.Key) <> 1) then raise new System.Exception('Could not configure DTLS identity.');
        fVerify := @Verify;
        DtlsProvider.SSL_CTX_set_verify(fContext,3,Handle.Zero);
        DtlsProvider.SSL_CTX_set_cert_verify_callback(fContext,Marshal.GetFunctionPointerForDelegate(fVerify),Handle.Zero);
        fSSL := DtlsProvider.SSL_new(fContext);
        if fSSL = Handle.Zero then raise new System.Exception('Could not create DTLS connection.');
        if (DtlsProvider.SSL_ctrl(fSSL,123,new IntPtr($fefd),Handle.Zero) = Handle.Zero) or
           (DtlsProvider.SSL_ctrl(fSSL,124,new IntPtr($fefd),Handle.Zero) = Handle.Zero) then raise new System.Exception('DTLS 1.2 unavailable.');
        DtlsProvider.SSL_set_options(fSSL,$1000);
        DtlsProvider.SSL_ctrl(fSSL,17,new IntPtr(1200),Handle.Zero);
        var kind := DtlsProvider.BIO_s_dgram_mem();
        fInput := DtlsProvider.BIO_new(kind);
        fOutput := DtlsProvider.BIO_new(kind);
        if (fInput = Handle.Zero) or (fOutput = Handle.Zero) then begin
          DtlsProvider.BIO_free(fInput);
          DtlsProvider.BIO_free(fOutput);
          raise new System.Exception('Could not allocate DTLS datagram buffers.');
        end;
        DtlsProvider.SSL_set_bio(fSSL,fInput,fOutput);
      except
        Close;
        raise;
      end;
    end;

    method StartRecords(aClient: Boolean);
    begin
      if aClient then DtlsProvider.SSL_set_connect_state(fSSL) else DtlsProvider.SSL_set_accept_state(fSSL);
    end;
    method RecordsReady: Boolean;
    begin
      result := true;
    end;
    method FeedRecord(a: array of Byte);
    begin
      if DtlsProvider.BIO_write(fInput,a,length(a)) <> length(a) then raise new System.Exception('DTLS input buffer full.');
    end;
    method TakeRecord: nullable array of Byte;
    begin
      result := CopyBuffer(DtlsProvider.BIO_read(fOutput,fBuffer,length(fBuffer)));
    end;
    method Established: Boolean;
    begin
      if not fReady then begin
        DtlsProvider.SSL_ctrl(fSSL,74,Handle.Zero,Handle.Zero);
        var status := DtlsProvider.SSL_do_handshake(fSSL);
        Check(status);
        fReady := status = 1;
      end;
      result := fReady;
    end;
    method Send(a: array of Byte);
    begin
      if DtlsProvider.SSL_write(fSSL,a,length(a)) <> length(a) then raise new System.Exception('Could not send DTLS record.');
    end;
    method Receive: nullable array of Byte;
    begin
      var count := DtlsProvider.SSL_read(fSSL,fBuffer,length(fBuffer));
      Check(count);
      result := CopyBuffer(count);
    end;
    method Close;
    begin
      DtlsProvider.SSL_free(fSSL);
      fSSL := Handle.Zero;
      DtlsProvider.SSL_CTX_free(fContext);
      fContext := Handle.Zero;
      fVerify := nil;
    end;
  end;
end.
