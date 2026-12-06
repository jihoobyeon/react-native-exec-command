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
	BOOL shouldClose = command.length > 0; // cd만 하는 경우는 창을 남김
	
	NSString *doneFile = [NSTemporaryDirectory()
  stringByAppendingPathComponent:
    [NSString stringWithFormat:@"exec-%@.code", [[NSUUID UUID] UUIDString]]];
	
	if (shouldClose) {
		shellCommand = [NSString stringWithFormat:@"cd %@ && %@; echo $? > %@",
			ShellQuote(cwd), [parts componentsJoinedByString:@" "], ShellQuote(doneFile)];
	} else {
		shellCommand = [NSString stringWithFormat:@"cd %@", ShellQuote(cwd)];
	} 
			
	NSString *escapedForAppleScript =
		[[shellCommand stringByReplacingOccurrencesOfString:@"\\"
																						 withString:@"\\\\"]
			stringByReplacingOccurrencesOfString:@"\""
																withString:@"\\\""];

	NSString *script;
	if (shouldClose) {
		script = [NSString stringWithFormat:
			@"set doneFile to \"%@\"\n"
			 "tell application \"Terminal\"\n"
			 "  activate\n"
			 "  set theTab to do script \"%@\"\n"
			 "  set theWindow to first window whose tabs contains theTab\n"
			 "end tell\n"
			 "repeat\n"
			 "  if (do shell script \"test -f \" & quoted form of doneFile & \" && echo 1 || echo 0\") is \"1\" then exit repeat\n"
			 "  try\n"
			 "    tell application \"Terminal\" to get id of theWindow\n"
			 "  on error\n"
			 "    return\n"   // 사용자가 창을 먼저 닫으면 종료
			 "  end try\n"
			 "  delay 0.3\n"
			 "end repeat\n"
			 "set exitCode to do shell script \"cat \" & quoted form of doneFile & \"; rm -f \" & quoted form of doneFile\n"
			 "if exitCode is \"0\" then\n"
			 "  try\n"
			 "    tell application \"Terminal\" to close theWindow\n"
			 "  end try\n"
			 "end if",
			doneFile, escapedForAppleScript];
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
