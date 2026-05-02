// Index.ets
import { webview } from '@kit.ArkWeb';
import promptAction from '@ohos.promptAction';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { common, abilityAccessCtrl, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

// 定义 JavaScript 代理对象接口
interface JsObject {
  fusionalert: (message: string) => void;
  fusionpicsave: (imageData: string) => void;
}

// 定义 JavaScriptProxy 接口
interface JavaScriptProxy {
  object: JsObject;
  name: string;
  methodList: Array<string>;
  controller: webview.WebviewController;
}

@Entry
@Component
struct WebViewPage {
  // 创建 WebView 控制器
  controller: webview.WebviewController = new webview.WebviewController();
  
  // 创建 JavaScript 代理对象
  jsProxy: JavaScriptProxy = {
    object: {
      fusionalert: (message: string) => {
        // 显示提示信息
        promptAction.showToast({
          message: message,
          duration: 2000
        });
        console.log('fusionalert called with message: ' + message);
      },
      fusionpicsave: async (imageData: string) => {
        try {
          console.log('fusionpicsave called with image data length: ' + imageData.length);
          
          // 检查是否为有效的base64数据URL
          if (!imageData.startsWith('data:image/')) {
            promptAction.showToast({
              message: '无效的图片数据格式',
              duration: 3000
            });
            return;
          }
          
          // 提取base64数据和MIME类型
          const commaIndex: number = imageData.indexOf(',');
          if (commaIndex === -1) {
            promptAction.showToast({
              message: '无效的base64数据格式',
              duration: 3000
            });
            return;
          }
          
          const mimeType: string = imageData.substring(5, imageData.indexOf(';'));
          const base64Data: string = imageData.substring(commaIndex + 1);
          
          console.log('图片MIME类型：' + mimeType);
          console.log('Base64数据长度：' + base64Data.length);
          
          // 解码base64数据为ArrayBuffer
          const base64Helper = new util.Base64Helper();
          const uint8Array: Uint8Array = base64Helper.decodeSync(base64Data, util.Type.MIME);
          const buffer: ArrayBuffer = uint8Array.buffer.slice(0, uint8Array.byteLength);
          
          // 获取上下文
          const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
          
          // 不需要请求权限，使用showAssetsCreationDialog方法保存图片
          
          // 创建临时文件到应用沙箱目录
          const cacheDir: string = context.cacheDir;
          const timestamp: number = new Date().getTime();
          let fileExtension: string = 'jpg';
          if (mimeType.includes('png')) {
            fileExtension = 'png';
          } else if (mimeType.includes('jpeg') || mimeType.includes('jpg')) {
            fileExtension = 'jpg';
          } else if (mimeType.includes('gif')) {
            fileExtension = 'gif';
          } else if (mimeType.includes('webp')) {
            fileExtension = 'webp';
          }
          
          const tempFileName: string = `temp_image_${timestamp}.${fileExtension}`;
          const tempFilePath: string = `${cacheDir}/${tempFileName}`;
          
          // 写入临时文件到沙箱
          const tempFile = await fileIo.open(tempFilePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
          await fileIo.write(tempFile.fd, buffer);
          await fileIo.close(tempFile.fd);
          
          // 使用showAssetsCreationDialog方法保存图片（无需权限）
          const phAccessHelper = photoAccessHelper.getPhotoAccessHelper(context);
          
          try {
            console.log('开始保存图片到图库，文件扩展名：' + fileExtension);
            
            // 将临时文件路径转换为URI
            const srcFileUri: string = fileUri.getUriFromPath(tempFilePath);
            console.log('源文件URI：' + srcFileUri);
            
            // 准备保存配置
            const photoCreationConfigs: Array<photoAccessHelper.PhotoCreationConfig> = [
              {
                fileNameExtension: fileExtension,
                photoType: photoAccessHelper.PhotoType.IMAGE,
                title: `fusion_saved_${timestamp}`,
                subtype: photoAccessHelper.PhotoSubtype.DEFAULT
              }
            ];
            
            // 使用showAssetsCreationDialog保存图片
            console.log('调用showAssetsCreationDialog保存图片...');
            const desFileUris: Array<string> = await phAccessHelper.showAssetsCreationDialog(
              [srcFileUri],
              photoCreationConfigs
            );
            
            if (desFileUris && desFileUris.length > 0) {
              console.log('图片保存成功，目标URI：' + desFileUris[0]);
              
              // 显示成功消息
              promptAction.showToast({
                message: `图片已成功保存到图库`,
                duration: 3000
              });
            } else {
              console.error('保存图片失败：返回的URI数组为空');
              promptAction.showToast({
                message: '保存图片失败：未返回有效的文件URI',
                duration: 3000
              });
              throw new Error('保存图片失败：未返回有效的文件URI');
            }
            
          } catch (error) {
            const err = error as BusinessError;
            console.error('保存图片失败，错误详情：', err);
            console.error('错误代码：', err.code);
            console.error('错误消息：', err.message);
            
            // 提供更友好的错误信息
            let errorMessage = '保存图片失败';
            if (err.code === 201) {
              errorMessage = '保存图片失败：权限不足';
            } else if (err.code === 13900012) {
              errorMessage = '保存图片失败：权限被拒绝';
            } else if (err.code === 13900020) {
              errorMessage = '保存图片失败：参数错误';
            } else if (err.code === 14000011) {
              errorMessage = '保存图片失败：系统内部错误';
            }
            
            promptAction.showToast({
              message: errorMessage + (err.code ? '，错误代码：' + err.code : ''),
              duration: 3000
            });
            
            throw new Error(`保存图片失败：${err.message}`);
          }
          
          // 清理临时文件
          try {
            await fileIo.unlink(tempFilePath);
          } catch (error) {
            console.error('清理临时文件失败：', error);
          }
          
        } catch (error) {
          console.error('保存图片失败：', error);
          promptAction.showToast({
            message: '保存图片失败：' + (error as Error).message,
            duration: 3000
          });
        }
      }
    },
    name: 'myProxy',
    methodList: ['fusionalert', 'fusionpicsave'],
    controller: this.controller
  };

  build() {
    Column() {
      // Web 组件 - 全屏显示本地网页
      Web({
        // 加载 rawfile 目录下的 index.html
        src: $rawfile('index.html'),
        controller: this.controller
      })
        .width('100%')
        .height('100%')
        // 启用 JavaScript，允许网页脚本执行
        .javaScriptAccess(true)
        // 注入 JavaScript 代理对象
        .javaScriptProxy(this.jsProxy)
        // 启用 DOM 存储，支持 localStorage/sessionStorage
        .domStorageAccess(true)
        // 允许文件访问（如需要）
        .fileAccess(true)
        // 缩放控制
        .zoomAccess(false)
        // 允许混合内容（HTTP 与 HTTPS 混合）
        .mixedMode(MixedMode.All)
        // 滚动条行为
        // .scrollBar(BarState.Auto)
        // 滚动方式
        .overScrollMode(OverScrollMode.NEVER)
        // 页面加载完成后执行 JavaScript
        .onPageEnd(() => {
          console.log('Web页面加载完成，注入OpenHarmony标记');
          try {
            this.controller.runJavaScript('window.__IS_OPENHARMONY = true; console.log("OpenHarmony环境标记已设置");');
          } catch (error) {
            console.error('注入JavaScript失败：', error);
          }
        })

    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.White)
  }
}