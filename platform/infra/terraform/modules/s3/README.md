# s3 Module

Wrapper around Terraform AWS modules with Cactus naming factory and standard tags.

## Purpose

Provisions S3 buckets with standardized naming and tagging conventions.

## Object Lock / WORM Support

The module exposes `object_lock_enabled` to enable S3 Object Lock on bucket creation (cannot be enabled post-creation; requires versioning). Once enabled, the RETENTION configuration (`aws_s3_bucket_object_lock_configuration`) is set by the **consumer project** (e.g., the `audit` project for immutable audit logs), NOT by this module.

The module provides the foundation; the calling project defines the retention mode (GOVERNANCE/COMPLIANCE), retention period, and legal hold defaults to meet compliance requirements (e.g., NFR-4 immutable audit trail).
