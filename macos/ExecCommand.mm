#import "ExecCommand.h"

static NSString *ShellQuote(NSString *value)
{
  NSString *escaped =
    [value stringByReplacingOccurrencesOfString:@"'"
                                    withString:@"'\\''"];

  return [NSString stringWithFormat:@"'%@'", escaped];
}

@implementation ExecCommand
- (void)exec:(NSString *)cwd
     command:(NSString *)command
        args:(NSArray *)args
     resolve:(RCTPromiseResolveBlock)resolve
      reject:(RCTPromiseRejectBlock)reject
{
	NSMutableArray<NSString *> *parts = [NSMutableArray array];
	[parts addObject:ShellQuote(command)];

	for (NSString *arg in args) {
		[parts addObject:ShellQuote(arg)];
	}

	NSString *shellCommand;
	if (command.length == 0) {
		shellCommand = [NSString stringWithFormat:@"cd %@", ShellQuote(cwd)];
	} else {
		// 기존 parts 조립 코드
		shellCommand = [NSString stringWithFormat:@"cd %@ && %@",
			ShellQuote(cwd), [parts componentsJoinedByString:@" "]];
	}
			
	NSString *escapedForAppleScript =
		[[shellCommand stringByReplacingOccurrencesOfString:@"\\"
																						 withString:@"\\\\"]
			stringByReplacingOccurrencesOfString:@"\""
																withString:@"\\\""];

	BOOL shouldClose = command.length > 0; // cd만 하는 경우는 창을 남김

	NSString *script;
	if (shouldClose) {
		script = [NSString stringWithFormat:
			@"tell application \"Terminal\"\n"
			 "activate\n"
			 "set theTab to do script \"%@\"\n"
			 "set theWindow to first window whose tabs contains theTab\n"
			 "delay 0.5\n"
			 "repeat while (busy of theTab)\n"
			 "delay 0.5\n"
			 "end repeat\n"
			 "close theWindow\n"
			 "end tell",
			escapedForAppleScript];
	} else {
		script = [NSString stringWithFormat:
			@"tell application \"Terminal\"\n"
			 "activate\n"
			 "do script \"%@\"\n"
			 "end tell",
			escapedForAppleScript];
	}

	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		NSTask *task = [[NSTask alloc] init];
		task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/osascript"];
		task.arguments = @[@"-e", script];

		NSError *error = nil;
		if (![task launchAndReturnError:&error]) {
			reject(@"TERMINAL_FAILED", error.localizedDescription, error);
			return;
		}

		[task waitUntilExit];

		if (task.terminationStatus != 0) {
			reject(@"TERMINAL_FAILED", @"Failed to run command in Terminal.", nil);
			return;
		}

		resolve(@"");
	});
}

- (std::shared_ptr<facebook::react::TurboModule>)getTurboModule:
    (const facebook::react::ObjCTurboModule::InitParams &)params
{
	return std::make_shared<facebook::react::NativeExecCommandSpecJSI>(params);
}

+ (NSString *)moduleName
{
	return @"ExecCommand";
}

@end
