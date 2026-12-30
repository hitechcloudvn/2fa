import { FlutterPlugin, MethodCall, MethodChannel } from '@ohos/flutter_ohos';
import { FlutterPluginBinding } from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/FlutterPlugin';
import { MethodResult } from '@ohos/flutter_ohos/src/main/ets/plugin/common/MethodChannel';
import { common } from '@kit.AbilityKit';
import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { userAuth } from '@kit.UserAuthenticationKit';

const ALIAS = 'vault_key';

/** Phía HarmonyOS của lớp `Bridge` trong lib/src/platform/bridge.dart. */
export default class PlatformBridge implements FlutterPlugin {
  private channel?: MethodChannel;
  private context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  getUniqueClassName(): string {
    return 'PlatformBridge';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.channel = new MethodChannel(binding.getBinaryMessenger(), 'vn.hitechcloud.authenticator/platform');
    this.channel.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        this.handle(call, result).catch((e: BusinessError) => {
          result.error(String(e.code), e.message, null);
        });
      }
    });
  }

  onDetachedFromEngine(binding: FlutterPluginBinding): void {
    this.channel?.setMethodCallHandler(null);
  }

  private async handle(call: MethodCall, result: MethodResult): Promise<void> {
    switch (call.method) {
      case 'setSecure': {
        const main = await window.getLastWindow(this.context);
        await main.setWindowPrivacyMode(call.args as boolean);
        result.success(null);
        break;
      }
      case 'filesDir':
        result.success(this.context.filesDir);
        break;
      case 'keyRead':
        result.success(await this.readKey());
        break;
      case 'keyWrite':
        await this.writeKey(call.args as string);
        result.success(null);
        break;
      case 'keyDelete':
        await this.deleteKey();
        result.success(null);
        break;
      case 'canAuthenticate':
        result.success(this.canAuthenticate());
        break;
      case 'authenticate':
        result.success(await this.authenticate(call.args as string));
        break;
      case 'scan':
        result.success(await this.scan());
        break;
      case 'pickFile':
        result.success(await this.pickFile(call.args as boolean));
        break;
      case 'saveFile':
        result.success(await this.saveFile(call.argument('name') as string, call.argument('bytes') as Uint8Array));
        break;
      case 'openUrl':
        await this.context.openLink(call.args as string);
        result.success(null);
        break;
      default:
        result.notImplemented();
    }
  }

  // Khoá kho nằm trong Asset Store: chỉ ứng dụng này đọc được, chỉ khi máy đã mở khoá màn hình.

  private keyQuery(): asset.AssetMap {
    const q: asset.AssetMap = new Map();
    q.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto(ALIAS));
    return q;
  }

  private async readKey(): Promise<string | null> {
    const q = this.keyQuery();
    q.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const found = await asset.query(q);
      const secret = found[0].get(asset.Tag.SECRET) as Uint8Array;
      return util.TextDecoder.create('utf-8').decodeToString(secret);
    } catch (e) {
      // Chỉ "không tìm thấy" mới là chưa có khoá. Lỗi khác phải báo lên, nếu không ứng dụng sẽ tưởng kho mới.
      if ((e as BusinessError).code === asset.ErrorCode.NOT_FOUND) {
        return null;
      }
      throw e as Error;
    }
  }

  private async writeKey(value: string): Promise<void> {
    const attributes = this.keyQuery();
    attributes.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(value));
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED);
    attributes.set(asset.Tag.SYNC_TYPE, asset.SyncType.THIS_DEVICE);
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    await asset.add(attributes);
  }

  private async deleteKey(): Promise<void> {
    try {
      await asset.remove(this.keyQuery());
    } catch (e) {
      if ((e as BusinessError).code !== asset.ErrorCode.NOT_FOUND) {
        throw e as Error;
      }
    }
  }

  private canAuthenticate(): boolean {
    try {
      userAuth.getAvailableStatus(userAuth.UserAuthType.PIN, userAuth.AuthTrustLevel.ATL1);
      return true;
    } catch (_) {
      return false;
    }
  }

  private authenticate(title: string): Promise<boolean> {
    const types: userAuth.UserAuthType[] = [userAuth.UserAuthType.PIN];
    for (const t of [userAuth.UserAuthType.FINGERPRINT, userAuth.UserAuthType.FACE]) {
      try {
        userAuth.getAvailableStatus(t, userAuth.AuthTrustLevel.ATL1);
        types.push(t);
      } catch (_) {
        // Máy không có hoặc chưa đăng ký kiểu này.
      }
    }
    return new Promise<boolean>((resolve) => {
      try {
        const auth = userAuth.getUserAuthInstance({
          challenge: cryptoFramework.createRandom().generateRandomSync(16).data,
          authType: types,
          authTrustLevel: userAuth.AuthTrustLevel.ATL1
        }, { title: title });
        auth.on('result', {
          onResult: (r: userAuth.UserAuthResult) => {
            auth.off('result');
            resolve(r.result === userAuth.UserAuthResultCode.SUCCESS);
          }
        });
        auth.start();
      } catch (_) {
        resolve(false);
      }
    });
  }

  /** Màn hình quét của hệ thống, nên ứng dụng không cần quyền camera. */
  private async scan(): Promise<string | null> {
    try {
      const r = await scanBarcode.startScanForResult(this.context, {
        scanTypes: [scanCore.ScanType.QR_CODE],
        enableAlbum: true
      });
      return r.originalValue;
    } catch (e) {
      if ((e as BusinessError).code === scanCore.ScanErrorCode.SCAN_SERVICE_CANCELED) {
        return null;
      }
      throw e as Error;
    }
  }

  private async pickFile(image: boolean): Promise<Uint8Array | null> {
    let uris: string[];
    if (image) {
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 1;
      uris = (await new photoAccessHelper.PhotoViewPicker().select(options)).photoUris;
    } else {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      uris = await new picker.DocumentViewPicker(this.context).select(options);
    }
    if (uris.length === 0) {
      return null;
    }
    const file = await fileIo.open(uris[0], fileIo.OpenMode.READ_ONLY);
    try {
      const bytes = new Uint8Array((await fileIo.stat(file.fd)).size);
      const chunk = new ArrayBuffer(64 * 1024);
      let offset = 0;
      while (offset < bytes.length) {
        const n = await fileIo.read(file.fd, chunk, { offset: offset });
        if (n <= 0) {
          break;
        }
        bytes.set(new Uint8Array(chunk, 0, Math.min(n, bytes.length - offset)), offset);
        offset += n;
      }
      return bytes;
    } finally {
      await fileIo.close(file);
    }
  }

  private async saveFile(name: string, bytes: Uint8Array): Promise<boolean> {
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [name];
    const uris = await new picker.DocumentViewPicker(this.context).save(options);
    if (uris.length === 0) {
      return false;
    }
    const file = await fileIo.open(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    try {
      let offset = 0;
      while (offset < bytes.length) {
        // slice() tạo vùng nhớ riêng, vì mảng nhận từ Flutter có thể là một phần của vùng nhớ lớn hơn.
        offset += await fileIo.write(file.fd, bytes.slice(offset).buffer as ArrayBuffer, { offset: offset });
      }
      await fileIo.fsync(file.fd);
    } finally {
      await fileIo.close(file);
    }
    return true;
  }
}
