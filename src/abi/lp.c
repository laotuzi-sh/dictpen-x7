#include <linux/module.h>
#include <linux/blkdev.h>
#include <linux/genhd.h>
#include <linux/device.h>
#include <scsi/scsi_device.h>
#include <linux/blk-mq.h>

static int __init lp_init(void)
{
	pr_info("LP gendisk fops=%zu queue=%zu priv=%zu flags=%zu state=%zu events=%zu efl=%zu part0=%zu size=%zu\n",
		offsetof(struct gendisk, fops), offsetof(struct gendisk, queue),
		offsetof(struct gendisk, private_data), offsetof(struct gendisk, flags),
		offsetof(struct gendisk, state), offsetof(struct gendisk, events),
		offsetof(struct gendisk, event_flags), offsetof(struct gendisk, part0),
		sizeof(struct gendisk));
	pr_info("LP hd_struct size=%zu start=%zu nr=%zu dev=%zu holder=%zu policy=%zu partno=%zu\n",
		sizeof(struct hd_struct), offsetof(struct hd_struct, start_sect),
		offsetof(struct hd_struct, nr_sects), offsetof(struct hd_struct, __dev),
		offsetof(struct hd_struct, holder_dir), offsetof(struct hd_struct, policy),
		offsetof(struct hd_struct, partno));
	pr_info("LP device size=%zu kobj=%zu parent=%zu class=%zu release=%zu init=%zu type=%zu\n",
		sizeof(struct device), offsetof(struct device, kobj), offsetof(struct device, parent),
		offsetof(struct device, class), offsetof(struct device, release),
		offsetof(struct device, init_name), offsetof(struct device, type));
	pr_info("LP kobject size=%zu\n", sizeof(struct kobject));
	pr_info("LP rq limits=%zu size=%zu rq_disk=%zu q_size=%zu\n",
		offsetof(struct request_queue, limits), sizeof(struct queue_limits),
		offsetof(struct request, rq_disk), sizeof(struct request_queue));
	pr_info("LP limits max_hw=%zu max_dev=%zu max_sectors=%zu max_seg=%zu phys=%zu log=%zu align=%zu io_min=%zu io_opt=%zu max_disc=%zu max_hw_disc=%zu max_ws=%zu max_wz=%zu gran=%zu dalign=%zu\n",
		offsetof(struct queue_limits, max_hw_sectors),
		offsetof(struct queue_limits, max_dev_sectors),
		offsetof(struct queue_limits, max_sectors),
		offsetof(struct queue_limits, max_segment_size),
		offsetof(struct queue_limits, physical_block_size),
		offsetof(struct queue_limits, logical_block_size),
		offsetof(struct queue_limits, alignment_offset),
		offsetof(struct queue_limits, io_min),
		offsetof(struct queue_limits, io_opt),
		offsetof(struct queue_limits, max_discard_sectors),
		offsetof(struct queue_limits, max_hw_discard_sectors),
		offsetof(struct queue_limits, max_write_same_sectors),
		offsetof(struct queue_limits, max_write_zeroes_sectors),
		offsetof(struct queue_limits, discard_granularity),
		offsetof(struct queue_limits, discard_alignment));
	pr_info("LP scsi_device size=%zu req_q=%zu gendev=%zu sdev=%zu\n",
		sizeof(struct scsi_device), offsetof(struct scsi_device, request_queue),
		offsetof(struct scsi_device, sdev_gendev), offsetof(struct scsi_device, sdev_dev));
	return -EINVAL;
}
module_init(lp_init);
MODULE_LICENSE("GPL");
