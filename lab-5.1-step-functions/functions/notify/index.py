"""Log pipeline status (extend to publish to SNS if needed)."""

import json


def handler(event, context):
    status = event.get("status", "UNKNOWN")
    message = event.get("message", "")
    stage = event.get("stage", "unknown")

    print(json.dumps({
        "pipeline_status": status,
        "stage": stage,
        "message": message,
        "event": event,
    }))

    return {"notified": True, "status": status}
