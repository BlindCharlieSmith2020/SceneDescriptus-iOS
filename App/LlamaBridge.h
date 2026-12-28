#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Thin Objective-C wrapper over the bundled llama.cpp + libmtmd runtime.
/// The runtime is statically linked into the app binary at build time
/// (Vendor/llama.xcframework, built in CI from pinned llama.cpp source).
/// Models themselves are NOT bundled: Charlie downloads the GGUF model and
/// mmproj projector in-app (ship-empty), and this bridge loads them from
/// the app container.
@interface SDLlamaDescriber : NSObject

/// System info string from the bundled llama.cpp, proving the runtime is
/// linked into this binary. Never nil in a build that includes the framework.
+ (NSString *)bundledRuntimeInfo;

/// Loads the text model GGUF and the vision projector (mmproj) GGUF.
/// Returns YES on success; on failure returns NO and sets errorMessage.
- (BOOL)loadModelAtPath:(NSString *)modelPath mmprojPath:(NSString *)mmprojPath;

/// Describes one frame. rgbData is packed RGB24, width*height*3 bytes.
/// Returns the model's description, or nil with errorMessage set.
/// The model stays loaded between frames; each call starts a fresh context
/// sequence so frames do not leak into each other.
- (nullable NSString *)describeRGB:(NSData *)rgbData
                             width:(NSInteger)width
                            height:(NSInteger)height
                            prompt:(NSString *)prompt
                         maxTokens:(NSInteger)maxTokens;

- (void)unload;
@property (nonatomic, readonly, getter=isLoaded) BOOL loaded;
@property (nonatomic, copy, readonly, nullable) NSString *errorMessage;

@end

NS_ASSUME_NONNULL_END
