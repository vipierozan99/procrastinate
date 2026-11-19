from __future__ import annotations

from django.db import migrations

from .. import migrations_utils


class Migration(migrations.Migration):
    operations = [
        migrations_utils.RunProcrastinateSQL(
            name="03.13.00_50_post_drop_unfenced_finish_and_retry.sql"
        ),
    ]
    name = "0049_post_drop_unfenced_finish_and_retry"
    dependencies = [
        ("procrastinate", "0048_pre_fence_finish_and_retry_on_attempts"),
    ]
