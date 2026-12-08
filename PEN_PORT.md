# PiliPlus 词典笔分支

本分支以 bggRGjQaUbCoE 与贡献者维护的 PiliPlus 2.2.1 为基线，提交为 `217fb54f51f6764176319bbdedab2a7522d75401`，沿用 GPLv3。保留上游对原作者和派生项目的致谢。[PiliPlus 原仓库](https://github.com/bggRGjQaUbCoE/PiliPlus/tree/217fb54f51f6764176319bbdedab2a7522d75401) · [PiliPala](https://github.com/guozhigq/pilipala) · [PiliPalaX](https://github.com/orz12/PiliPalaX) · [许可证](LICENSE)

词典笔改动包括 Linux runner 的返回事件、小屏播放器、音量控制与定位恢复。`ports/cnativeapi/` 使用 LiJianying 等维护的 cnativeapi 0.5.10，含 nativeapi-core 源码，调整了 Dart 构建 hook 的目标 sysroot；两份 MIT 声明随源码保留。[cnativeapi](https://github.com/libnativeapi/nativeapi) · [nativeapi-core](https://github.com/libnativeapi/nativeapi-core) · [绑定许可](ports/cnativeapi/LICENSE) · [原生库许可](ports/cnativeapi/cxx_impl/LICENSE)

将本仓库克隆为 `piliplus/`。集成配方使用 Flutter 3.47.9、Linux ARM64 sysroot 和 `PILIPLUS_PEN=true`；SDK 准备、原生插件检查和分包在集成仓库维护。词典笔改动请向本仓库 `pen` 分支提交 PR，记录点播或直播、是否出声、播放时长和验证环境。[构建配方](https://github.com/Magniswan/denial-port/blob/main/tools/build-piliplus.sh) · [移植指南](https://github.com/Magniswan/denial-port/blob/main/docs/app-porting.md)
