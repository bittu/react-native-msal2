#import "RNMSAL.h"
#import <React/RCTConvert.h>
#import <MSAL/MSAL.h>
#import "UIViewController+RNMSALUtils.h"

static MSALPublicClientApplication *application;

static void RNMSALRejectWithError(RCTPromiseRejectBlock reject, NSError *error)
{
    reject([NSString stringWithFormat:@"%d", (int)error.code], error.description, error);
}

static void RNMSALRejectWithException(RCTPromiseRejectBlock reject, NSException *exception)
{
    reject(exception.name, exception.reason, nil);
}

/// Rejects and returns NO when `createPublicClientApplication` has not succeeded yet.
static BOOL RNMSALRequireApplication(RCTPromiseRejectBlock reject)
{
    if (application) {
        return YES;
    }
    reject(@"RNMSAL_NOT_INITIALIZED",
           @"The MSAL application has not been created. Call createPublicClientApplication first.",
           nil);
    return NO;
}

@implementation RNMSAL

RCT_EXPORT_MODULE()

+ (BOOL)requiresMainQueueSetup
{
    return NO;
}

- (dispatch_queue_t)methodQueue
{
    return dispatch_get_main_queue();
}

RCT_REMAP_METHOD(createPublicClientApplication,
                 config:(NSDictionary*)config
                 resolver:(RCTPromiseResolveBlock)resolve
                 rejecter:(RCTPromiseRejectBlock)reject)
{
    @try {
        NSError *msalError = nil;

        // Required
        NSDictionary* auth = [RCTConvert NSDictionary:config[@"auth"]];
        NSString* clientId = [RCTConvert NSString:auth[@"clientId"]];

        // Optional
        NSString* authority = [RCTConvert NSString:auth[@"authority"]];
        NSArray<NSString*> * knownAuthorities = [RCTConvert NSStringArray:auth[@"knownAuthorities"]];
        NSString* redirectUri = [RCTConvert NSString:auth[@"redirectUri"]];

        MSALPublicClientApplicationConfig *applicationConfig = [[MSALPublicClientApplicationConfig alloc] initWithClientId:clientId];

        if (authority) {
            MSALB2CAuthority *msalAuthority = [[MSALB2CAuthority alloc] initWithURL:[NSURL URLWithString:authority] error:&msalError];
            if (msalError) {
                RNMSALRejectWithError(reject, msalError);
                return;
            }
            applicationConfig.authority = msalAuthority;
        }

        if (knownAuthorities) {
            NSMutableArray<MSALB2CAuthority*> * msalKnownAuthorities = [NSMutableArray arrayWithCapacity:knownAuthorities.count];
            for (NSString *authorityString in knownAuthorities) {
                MSALB2CAuthority *a = [[MSALB2CAuthority alloc] initWithURL:[NSURL URLWithString:authorityString] error:&msalError];
                if (msalError) {
                    RNMSALRejectWithError(reject, msalError);
                    return;
                }
                [msalKnownAuthorities addObject:a];
            }
            applicationConfig.knownAuthorities = msalKnownAuthorities;
        }

        if (redirectUri) {
            applicationConfig.redirectUri = redirectUri;
        }

        applicationConfig.cacheConfig.keychainSharingGroup = [NSBundle mainBundle].bundleIdentifier;

        application = [[MSALPublicClientApplication alloc] initWithConfiguration:applicationConfig error:&msalError];
        if (msalError) {
            RNMSALRejectWithError(reject, msalError);
            return;
        }

        resolve(nil);
    } @catch (NSException *exception) {
        RNMSALRejectWithException(reject, exception);
    }
}

RCT_REMAP_METHOD(acquireToken,
                 interactiveParams:(NSDictionary*)params
                 resolver:(RCTPromiseResolveBlock)resolve
                 rejecter:(RCTPromiseRejectBlock)reject)
{
    if (!RNMSALRequireApplication(reject)) {
        return;
    }
    @try {
        // Required parameters
        NSArray<NSString *> *scopes = [RCTConvert NSStringArray:params[@"scopes"]];

        // Optional parameters
        NSString *authority = [RCTConvert NSString:params[@"authority"]];
        NSUInteger promptType = [RCTConvert NSUInteger:params[@"promptType"]];
        NSString *loginHint = [RCTConvert NSString:params[@"loginHint"]];
        NSDictionary<NSString *,NSString *> *extraQueryParameters = [RCTConvert NSDictionary:params[@"extraQueryParameters"]];
        NSArray<NSString *> *extraScopesToConsent = [RCTConvert NSStringArray:params[@"extraScopesToConsent"]];
        NSDictionary * webviewParameters = [RCTConvert NSDictionary:params[@"webviewParameters"]];
        NSUInteger webviewType = [RCTConvert NSUInteger:webviewParameters[@"ios_webviewType"]];
        NSInteger presentationStyle = [RCTConvert NSInteger:webviewParameters[@"ios_presentationStyle"]];
        BOOL prefersEphemeralWebBrowserSession = [RCTConvert BOOL:webviewParameters[@"ios_prefersEphemeralWebBrowserSession"]];

        // Configure interactive token parameters
        UIViewController *viewController = [UIViewController currentViewController];
        MSALWebviewParameters *webParameters = [[MSALWebviewParameters alloc] initWithAuthPresentationViewController:viewController];
        webParameters.webviewType = webviewType;
        webParameters.presentationStyle = presentationStyle;
        webParameters.prefersEphemeralWebBrowserSession = prefersEphemeralWebBrowserSession;

        MSALInteractiveTokenParameters *interactiveParams = [[MSALInteractiveTokenParameters alloc] initWithScopes:scopes webviewParameters:webParameters];
        interactiveParams.promptType = promptType;
        interactiveParams.loginHint = loginHint;
        interactiveParams.extraQueryParameters = extraQueryParameters;
        interactiveParams.extraScopesToConsent = extraScopesToConsent;
        if (authority) {
            interactiveParams.authority = [[MSALB2CAuthority alloc] initWithURL:[NSURL URLWithString:authority] error:nil];
        }

        // Send request
        [application acquireTokenWithParameters:interactiveParams completionBlock:^(MSALResult * _Nullable result, NSError * _Nullable error) {
            if (error) {
                RNMSALRejectWithError(reject, error);
            } else if (result) {
                resolve([self MSALResultToDictionary:result withAuthority:authority]);
            } else {
                resolve(nil);
            }
        }];
    } @catch (NSException *exception) {
        RNMSALRejectWithException(reject, exception);
    }
}

RCT_REMAP_METHOD(acquireTokenSilent,
                 silentParams:(NSDictionary*)params
                 resolver:(RCTPromiseResolveBlock)resolve
                 rejecter:(RCTPromiseRejectBlock)reject)
{
    if (!RNMSALRequireApplication(reject)) {
        return;
    }
    @try {
        NSError *msalError = nil;

        // Required parameters
        NSArray<NSString *> *scopes = [RCTConvert NSStringArray:params[@"scopes"]];
        NSDictionary * accountIn = [RCTConvert NSDictionary:params[@"account"]];
        NSString *accountIdentifier = [RCTConvert NSString:accountIn[@"identifier"]];

        // Optional parameters
        NSString *authority = [RCTConvert NSString:params[@"authority"]];
        BOOL forceRefresh = [RCTConvert BOOL:params[@"forceRefresh"]];

        MSALAccount *account = [application accountForIdentifier:accountIdentifier error:&msalError];
        if (msalError) {
            RNMSALRejectWithError(reject, msalError);
            return;
        }
        if (!account) {
            reject(@"RNMSAL_ACCOUNT_NOT_FOUND", @"No account found for the given identifier.", nil);
            return;
        }

        // Configure silent token parameters
        MSALSilentTokenParameters *silentParams = [[MSALSilentTokenParameters alloc] initWithScopes:scopes account:account];
        silentParams.forceRefresh = forceRefresh;
        if (authority) {
            silentParams.authority = [[MSALB2CAuthority alloc] initWithURL:[NSURL URLWithString:authority] error:nil];
        }

        // Send request
        [application acquireTokenSilentWithParameters:silentParams completionBlock:^(MSALResult * _Nullable result, NSError * _Nullable error) {
            if (error) {
                RNMSALRejectWithError(reject, error);
            } else if (result) {
                resolve([self MSALResultToDictionary:result withAuthority:authority]);
            } else {
                resolve(nil);
            }
        }];
    } @catch (NSException *exception) {
        RNMSALRejectWithException(reject, exception);
    }
}

RCT_REMAP_METHOD(getAccounts,
                 resolver:(RCTPromiseResolveBlock)resolve
                 rejecter:(RCTPromiseRejectBlock)reject)
{
    if (!RNMSALRequireApplication(reject)) {
        return;
    }
    @try {
        NSError *msalError = nil;
        NSArray<MSALAccount *> *msalAccounts = [application allAccounts:&msalError];
        if (msalError) {
            RNMSALRejectWithError(reject, msalError);
            return;
        }

        NSMutableArray *accounts = [NSMutableArray arrayWithCapacity:msalAccounts.count];
        for (MSALAccount *account in msalAccounts) {
            [accounts addObject:[self MSALAccountToDictionary:account]];
        }
        resolve(accounts);
    } @catch (NSException *exception) {
        RNMSALRejectWithException(reject, exception);
    }
}

RCT_REMAP_METHOD(getAccount,
                 accoundIdentifier:(NSString*)accountIdentifier
                 resolver:(RCTPromiseResolveBlock)resolve
                 rejecter:(RCTPromiseRejectBlock)reject)
{
    if (!RNMSALRequireApplication(reject)) {
        return;
    }
    @try {
        NSError *msalError = nil;
        MSALAccount *account = [application accountForIdentifier:accountIdentifier error:&msalError];
        if (msalError) {
            RNMSALRejectWithError(reject, msalError);
            return;
        }

        resolve(account ? [self MSALAccountToDictionary:account] : nil);
    } @catch (NSException *exception) {
        RNMSALRejectWithException(reject, exception);
    }
}

RCT_REMAP_METHOD(removeAccount,
                 accountParams:(NSDictionary*)accountParams
                 resolver:(RCTPromiseResolveBlock)resolve
                 rejecter:(RCTPromiseRejectBlock)reject)
{
    if (!RNMSALRequireApplication(reject)) {
        return;
    }
    @try {
        NSError *msalError = nil;

        // Required parameters
        NSString *accountIdentifier = [RCTConvert NSString:accountParams[@"identifier"]];

        MSALAccount *account = [application accountForIdentifier:accountIdentifier error:&msalError];
        if (msalError) {
            RNMSALRejectWithError(reject, msalError);
            return;
        }
        if (!account) {
            reject(@"RNMSAL_ACCOUNT_NOT_FOUND", @"No account found for the given identifier.", nil);
            return;
        }

        BOOL removed = [application removeAccount:account error:&msalError];
        if (msalError) {
            RNMSALRejectWithError(reject, msalError);
            return;
        }
        resolve(@(removed));
    } @catch (NSException *exception) {
        RNMSALRejectWithException(reject, exception);
    }
}

RCT_REMAP_METHOD(signout,
                 signoutParams:(NSDictionary*)params
                 resolver:(RCTPromiseResolveBlock)resolve
                 rejecter:(RCTPromiseRejectBlock)reject)
{
    if (!RNMSALRequireApplication(reject)) {
        return;
    }
    @try {
        NSError *msalError = nil;

        // Required parameters
        NSDictionary * accountIn = [RCTConvert NSDictionary:params[@"account"]];
        NSString *accountIdentifier = [RCTConvert NSString:accountIn[@"identifier"]];

        // Optional parameters
        BOOL signoutFromBrowser = [RCTConvert BOOL:params[@"signoutFromBrowser"]];
        NSDictionary * webviewParameters = [RCTConvert NSDictionary:params[@"webviewParameters"]];
        BOOL prefersEphemeralWebBrowserSession = [RCTConvert BOOL:webviewParameters[@"ios_prefersEphemeralWebBrowserSession"]];

        MSALAccount *account = [application accountForIdentifier:accountIdentifier error:&msalError];
        if (msalError) {
            RNMSALRejectWithError(reject, msalError);
            return;
        }
        if (!account) {
            reject(@"RNMSAL_ACCOUNT_NOT_FOUND", @"No account found for the given identifier.", nil);
            return;
        }

        UIViewController *viewController = [UIViewController currentViewController];
        MSALWebviewParameters *webParameters = [[MSALWebviewParameters alloc] initWithAuthPresentationViewController:viewController];
        webParameters.prefersEphemeralWebBrowserSession = prefersEphemeralWebBrowserSession;

        MSALSignoutParameters *signoutParameters = [[MSALSignoutParameters alloc] initWithWebviewParameters:webParameters];
        signoutParameters.signoutFromBrowser = signoutFromBrowser;

        [application signoutWithAccount:account signoutParameters:signoutParameters completionBlock:^(BOOL success, NSError * _Nullable error) {
            if (error) {
                RNMSALRejectWithError(reject, error);
            } else {
                resolve(@(success));
            }
        }];
    } @catch (NSException *exception) {
        RNMSALRejectWithException(reject, exception);
    }
}

- (NSDictionary*)MSALResultToDictionary:(nonnull MSALResult*)result withAuthority:(NSString*)authority
{
    NSMutableDictionary *account = [[self MSALAccountToDictionary:result.account] mutableCopy];

    // Unpack the payload from the JWT to get the user id when accountClaims is null
    if (!result.account.accountClaims) {
        NSDictionary<NSString *, id> *claims = [self decodeJWTPayload:result.accessToken];
        if (claims) {
            account[@"claims"] = claims;
        }
    }

    return @{
        @"accessToken": result.accessToken,
        @"expiresOn": @([result.expiresOn timeIntervalSince1970]),
        @"idToken": result.idToken ?: [NSNull null],
        @"scopes": result.scopes,
        @"authority": authority ?: application.configuration.authority.url.absoluteString ?: [NSNull null],
        @"tenantId": result.tenantProfile.tenantId ?: [NSNull null],
        @"account": account,
    };
}

- (NSDictionary*)MSALAccountToDictionary:(nonnull MSALAccount*)account
{
    return @{
        @"identifier": account.identifier ?: [NSNull null],
        @"username": account.username ?: [NSNull null],
        @"environment": account.environment ?: [NSNull null],
        @"claims": account.accountClaims ?: [NSNull null],
        @"tenantId": account.homeAccountId.tenantId ?: [NSNull null],
    };
}

/**
 * Converts a base64url string (RFC 4648 §5, unpadded) to standard padded base64.
 */
- (NSString *)decodeBase64StringWithPadding:(NSString *)encodedString
{
    NSString *base64 = [encodedString stringByReplacingOccurrencesOfString:@"-" withString:@"+"];
    base64 = [base64 stringByReplacingOccurrencesOfString:@"_" withString:@"/"];

    NSUInteger remainder = base64.length % 4;
    if (remainder > 0) {
        base64 = [base64 stringByPaddingToLength:base64.length + (4 - remainder) withString:@"=" startingAtIndex:0];
    }
    return base64;
}

/**
 * Decodes the payload part of a JWT. Returns nil when the token is not a JWT.
 * The payload contains user claims, so it is never logged.
 */
- (NSDictionary<NSString *, id> *)decodeJWTPayload:(NSString *)jwt
{
    NSArray<NSString *> *parts = [jwt componentsSeparatedByString:@"."];
    if (parts.count != 3) {
        return nil;
    }

    NSString *base64 = [self decodeBase64StringWithPadding:parts[1]];
    NSData *payloadData = [[NSData alloc] initWithBase64EncodedString:base64 options:0];
    if (!payloadData) {
        return nil;
    }

    id json = [NSJSONSerialization JSONObjectWithData:payloadData options:0 error:nil];
    return [json isKindOfClass:[NSDictionary class]] ? json : nil;
}

@end
