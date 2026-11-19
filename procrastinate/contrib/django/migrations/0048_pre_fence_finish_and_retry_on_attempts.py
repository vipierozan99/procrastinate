from __future__ import annotations

from django.db import migrations

from .. import migrations_utils


class Migration(migrations.Migration):
    operations = [
        migrations_utils.RunProcrastinateSQL(
            name="03.13.00_01_pre_fence_finish_and_retry_on_attempts.sql"
        ),
    ]
    name = "0048_pre_fence_finish_and_retry_on_attempts"
    dependencies = [
        ("procrastinate", "0047_post_drop_id_lock_index"),
    ]
