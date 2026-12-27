// CFLAGS: -fno-objc-arc -framework Foundation
// Whether a reply handler is freed after a peer has answered.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <xpc/xpc.h>
static int freed, answered;
@interface Held : NSObject
@end
@implementation Held
- (void) dealloc { freed++; [super dealloc]; }
@end
int main(void) {
    dispatch_queue_t queue = dispatch_queue_create("test.server", NULL);
    xpc_connection_t listener = xpc_connection_create(NULL, queue);
    xpc_connection_set_event_handler(listener, ^(xpc_object_t peer) {
        if (xpc_get_type(peer) != XPC_TYPE_CONNECTION)
            return;
        xpc_connection_set_event_handler((xpc_connection_t) peer, ^(xpc_object_t message) {
            if (xpc_get_type(message) != XPC_TYPE_DICTIONARY)
                return;
            Held *held = [[Held alloc] init];
            xpc_object_t question = xpc_dictionary_create(NULL, NULL, 0);
            xpc_connection_send_message_with_reply((xpc_connection_t) peer, question, queue, ^(xpc_object_t reply) {
                [held self];
                answered += xpc_get_type(reply) == XPC_TYPE_DICTIONARY;
            });
            xpc_release(question);
            [held release];
        });
        xpc_connection_resume((xpc_connection_t) peer);
    });
    xpc_connection_resume(listener);
    xpc_connection_t client = xpc_connection_create_from_endpoint(xpc_endpoint_create(listener));
    xpc_connection_set_event_handler(client, ^(xpc_object_t question) {
        xpc_object_t reply = xpc_get_type(question) == XPC_TYPE_DICTIONARY ? xpc_dictionary_create_reply(question) : NULL;
        if (reply != NULL) {
            xpc_connection_send_message(client, reply);
            xpc_release(reply);
        }
    });
    xpc_connection_resume(client);
    xpc_object_t hello = xpc_dictionary_create(NULL, NULL, 0);
    xpc_connection_send_message(client, hello);
    for (int i = 0; i < 50 && !freed; i++)
        usleep(100000);
    printf("answered %d, handler %s\n", answered, freed ? "freed" : "KEPT");
    puts(answered == 1 && freed == 1 ? "PASSED" : "FAILED");
    return !(answered == 1 && freed == 1);
}
